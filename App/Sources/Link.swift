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

/// Everything the iPhone sends goes to every connected remote (0.5: an iPad and a Mac together).
final class Fanout: @unchecked Sendable {
    private let lock = NSLock()
    private var all: [Line] = []
    var lines: [Line] { lock.lock(); defer { lock.unlock() }; return all }
    func set(_ l: [Line]) { lock.lock(); all = l; lock.unlock() }
    func send(_ kind: Wire.Kind, _ payload: Data) { for l in lines { l.send(kind, payload) } }
    func send(_ message: Message) { for l in lines { l.send(message) } }
    /// The slowest remote decides when video frames are dropped.
    var pending: Int { lines.map(\.pending).max() ?? 0 }
}

/// The iPhone side: offers itself and takes up to three iPads or Macs at once. Used from the main queue
/// (the camera's frame queue only reads `line`).
final class CameraServer: @unchecked Sendable {
    static let most = 3
    private var listener: NWListener?
    private let fanout = Fanout()
    private var names: [ObjectIdentifier: String] = [:]
    /// Nil while no remote is connected.
    var line: Fanout? { fanout.lines.isEmpty ? nil : fanout }
    var onFrame: ((Wire.Kind, Data) -> Void)?
    /// true each time a remote joins; false when the last one has gone.
    var onConnected: ((Bool) -> Void)?
    /// The names the connected remotes gave ("iPad", "Mac").
    var onRemotes: (([String]) -> Void)?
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
        dropAll()
    }

    func disconnect() {
        dropAll()
        onConnected?(false)
    }

    private func dropAll() {
        let old = fanout.lines
        fanout.set([]); names = [:]
        old.forEach { $0.cancel() }
        onRemotes?([])
    }

    private func accept(_ conn: NWConnection) {
        var now = fanout.lines
        if now.count >= Self.most, let oldest = now.first {  // the oldest makes room
            now.removeFirst(); names[ObjectIdentifier(oldest)] = nil; oldest.cancel()
        }
        let l = Line(conn)
        l.onFrame = { [weak self, weak l] kind, data in
            guard let self, let l else { return }
            if kind == .message, case let .hello(h)? = Wire.decodeMessage(data) {
                self.names[ObjectIdentifier(l)] = h.deviceName
                self.tellNames()
            }
            self.onFrame?(kind, data)
        }
        l.onState = { [weak self, weak l] state in
            guard let self, let l, self.fanout.lines.contains(where: { $0 === l }) else { return }
            switch state {
            case .ready: self.onConnected?(true)
            case .failed, .cancelled:
                self.fanout.set(self.fanout.lines.filter { $0 !== l })
                self.names[ObjectIdentifier(l)] = nil
                self.tellNames()
                if self.fanout.lines.isEmpty { self.onConnected?(false) }
            default: break
            }
        }
        fanout.set(now + [l])
        l.start()
    }

    private func tellNames() {
        onRemotes?(fanout.lines.compactMap { names[ObjectIdentifier($0)] })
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
