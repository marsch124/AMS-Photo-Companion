import Foundation
import Network
import PhotoCore

/// One open line between the iPhone and the iPad/Mac. Reads frames (kind + length + bytes) and hands them on.
final class Line: @unchecked Sendable {
    let connection: NWConnection
    private let queue: DispatchQueue
    /// Called on the main queue.
    var onFrame: ((Wire.Kind, Data) -> Void)?
    var onState: ((NWConnection.State) -> Void)?
    /// Frames sent but not yet gone out; video is dropped when this grows.
    private(set) var inFlight = 0
    private let lock = NSLock()

    init(_ connection: NWConnection) {
        self.connection = connection
        queue = DispatchQueue(label: "amsphoto.line")
    }

    func start() {
        connection.stateUpdateHandler = { [weak self] state in
            DispatchQueue.main.async { self?.onState?(state) }
        }
        connection.start(queue: queue)
        readHeader()
    }

    func cancel() { connection.cancel() }

    var pending: Int { lock.lock(); defer { lock.unlock() }; return inFlight }

    func send(_ kind: Wire.Kind, _ payload: Data) {
        lock.lock(); inFlight += 1; lock.unlock()
        connection.send(content: Wire.frame(kind, payload), completion: .contentProcessed { [weak self] _ in
            guard let self else { return }
            self.lock.lock(); self.inFlight -= 1; self.lock.unlock()
        })
    }

    func send(_ message: Message) {
        send(.message, (try? JSONEncoder().encode(message)) ?? Data())
    }

    private func readHeader() {
        connection.receive(minimumIncompleteLength: Wire.headerSize, maximumLength: Wire.headerSize) { [weak self] data, _, done, error in
            guard let self else { return }
            guard error == nil, let data, let head = Wire.header(data) else {
                if done || error != nil { self.connection.cancel() }
                return
            }
            if head.length == 0 { self.deliver(head.kind, Data()); self.readHeader(); return }
            self.readBody(head.kind, head.length, into: Data())
        }
    }

    private func readBody(_ kind: Wire.Kind, _ length: Int, into buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: length - buffer.count) { [weak self] data, _, _, error in
            guard let self else { return }
            guard error == nil, let data else { self.connection.cancel(); return }
            var b = buffer; b.append(data)
            if b.count < length { self.readBody(kind, length, into: b); return }
            self.deliver(kind, b)
            self.readHeader()
        }
    }

    private func deliver(_ kind: Wire.Kind, _ data: Data) {
        DispatchQueue.main.async { [weak self] in self?.onFrame?(kind, data) }
    }

    static func parameters() -> NWParameters {
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        tcp.enableKeepalive = true
        tcp.keepaliveIdle = 5
        let p = NWParameters(tls: nil, tcp: tcp)
        // Apple's peer-to-peer Wi-Fi (as AirDrop): works with no Wi-Fi network around.
        p.includePeerToPeer = true
        p.serviceClass = .interactiveVideo
        return p
    }
}

/// The iPhone side: offers itself and takes one iPad or Mac at a time. Used from the main queue
/// (the camera's frame queue only reads `line`).
final class CameraServer: @unchecked Sendable {
    private var listener: NWListener?
    private(set) var line: Line?
    var onFrame: ((Wire.Kind, Data) -> Void)?
    var onConnected: ((Bool) -> Void)?
    var name = "iPhone"

    func start() {
        guard listener == nil else { return }
        do {
            let l = try NWListener(using: Line.parameters())
            l.service = NWListener.Service(name: name, type: Wire.serviceType)
            l.newConnectionHandler = { [weak self] conn in
                DispatchQueue.main.async { self?.accept(conn) }
            }
            l.stateUpdateHandler = { [weak self] state in
                if case .failed = state {
                    DispatchQueue.main.async {
                        self?.listener?.cancel(); self?.listener = nil
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self?.start() }
                    }
                }
            }
            l.start(queue: .main)
            listener = l
        } catch {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.start() }
        }
    }

    func stop() {
        listener?.cancel(); listener = nil
        line?.cancel(); line = nil
    }

    func disconnect() {
        line?.cancel(); line = nil
        onConnected?(false)
    }

    private func accept(_ conn: NWConnection) {
        line?.cancel()  // the newest remote wins
        let l = Line(conn)
        l.onFrame = { [weak self] kind, data in self?.onFrame?(kind, data) }
        l.onState = { [weak self, weak l] state in
            guard let self, let l, self.line === l else { return }
            switch state {
            case .ready: self.onConnected?(true)
            case .failed, .cancelled: self.line = nil; self.onConnected?(false)
            default: break
            }
        }
        line = l
        l.start()
    }
}

/// The iPad/Mac side: finds iPhones nearby and links to one.
@MainActor
final class RemoteClient {
    struct Found: Identifiable, Hashable {
        let endpoint: NWEndpoint
        let name: String
        var id: String { name }
    }

    private var browser: NWBrowser?
    private(set) var line: Line?
    var onFound: (([Found]) -> Void)?
    var onFrame: ((Wire.Kind, Data) -> Void)?
    var onConnected: ((Bool, String?) -> Void)?

    func browse() {
        guard browser == nil else { return }
        let b = NWBrowser(for: .bonjour(type: Wire.serviceType, domain: nil), using: Line.parameters())
        b.browseResultsChangedHandler = { [weak self] results, _ in
            let found = results.compactMap { r -> Found? in
                if case let .service(name, _, _, _) = r.endpoint { return Found(endpoint: r.endpoint, name: name) }
                return nil
            }.sorted { $0.name < $1.name }
            DispatchQueue.main.async { self?.onFound?(found) }
        }
        b.stateUpdateHandler = { [weak self] state in
            if case .failed = state {
                DispatchQueue.main.async {
                    self?.browser?.cancel(); self?.browser = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self?.browse() }
                }
            }
        }
        b.start(queue: .main)
        browser = b
    }

    func connect(_ found: Found) {
        line?.cancel()
        let l = Line(NWConnection(to: found.endpoint, using: Line.parameters()))
        l.onFrame = { [weak self] kind, data in self?.onFrame?(kind, data) }
        l.onState = { [weak self, weak l] state in
            guard let self, let l, self.line === l else { return }
            switch state {
            case .ready: self.onConnected?(true, found.name)
            case .failed, .cancelled: self.line = nil; self.onConnected?(false, found.name)
            case .waiting: l.cancel()
            default: break
            }
        }
        line = l
        l.start()
    }

    func disconnect() {
        let l = line
        line = nil
        l?.cancel()
        onConnected?(false, nil)
    }

    func send(_ command: Command) { line?.send(.command(command)) }
}
