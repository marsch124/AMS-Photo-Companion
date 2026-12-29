import Foundation
import Observation
import Photos
import PhotoCore
import SwiftUI
#if os(macOS)
import AppKit
#else
import AudioToolbox
#endif

/// The iPad/Mac side: what the remote screen shows and what it sends.
@Observable
@MainActor
final class RemoteModel {
    enum Link: Equatable { case looking, connecting(String), connected(String) }

    struct Received: Identifiable, Equatable {
        let id = UUID()
        let name: String
        let url: URL
        var saved = false
    }

    var link: Link = .looking
    var found: [RemoteClient.Found] = []
    var state = CameraState()
    var overlay: OverlayFrame?
    var photos: [Received] = []
    var note: String?
    var showPhotos = false
    var showSettings = false
    var videoSize: CGSize = CGSize(width: 960, height: 1280)
    /// Shown helpers (kept on this device).
    var helpers = Helpers.load() { didSet { helpers.save(); sendOverlays() } }
    var saveEverything = UserDefaults.standard.bool(forKey: "saveEverything") {
        didSet { UserDefaults.standard.set(saveEverything, forKey: "saveEverything") }
    }
    /// Click when the iPhone takes a photo (0.4); the blink always shows.
    var shutterSound = UserDefaults.standard.object(forKey: "shutterSound") as? Bool ?? true {
        didSet { UserDefaults.standard.set(shutterSound, forKey: "shutterSound") }
    }
    /// What happens with each new photo (0.7): it stays open until Close, shows for 2 s, or is not shown.
    /// Before 0.7 this was the switch "Show each photo for 2 s" (`showEachPhoto`): off stays off, on becomes "stay".
    var afterPhoto = AfterPhoto.stored(raw: UserDefaults.standard.string(forKey: "afterPhoto"),
                                       oldSwitch: UserDefaults.standard.object(forKey: "showEachPhoto") as? Bool) {
        didSet { UserDefaults.standard.set(afterPhoto.rawValue, forKey: "afterPhoto") }
    }
    /// A warning sound when the iPhone's battery is low or it gets hot (0.5).
    var warningSounds = UserDefaults.standard.object(forKey: "warningSounds") as? Bool ?? true {
        didSet { UserDefaults.standard.set(warningSounds, forKey: "warningSounds") }
    }
    /// The photo shown big over the live picture right now.
    var shownPhoto: Received? { didSet { if shownPhoto?.id != oldValue?.id { shownSince = Date() } } }
    /// The shown photo stays until Close and can be zoomed and flicked through (0.7).
    var shownStays = false
    /// Goes up with each brand-new photo shown: the viewer goes back to the whole photo.
    var shownArrivals = 0
    @ObservationIgnored private var shownToken = UUID()
    @ObservationIgnored private var batteryWarned = false
    /// The saved setups (iCloud, mirrored on the device).
    @ObservationIgnored let setupStore = SetupStore()
    /// Goes up once per photo taken; the live picture blinks white on each change.
    var blinks = 0
    /// Pro › Pick white: the next tap on the picture sets the white balance instead of the focus (0.5).
    var pickingWhite = false { didSet { if pickingWhite { hideShownPhoto() } } }
    @ObservationIgnored private var hadState = false
    /// 0.6 Movement shutter: drag a box on the picture.
    var drawingMotion = false { didSet { if drawingMotion { hideShownPhoto() } } }
    /// 0.6 Follow focus: the next tap on the picture is what focus follows.
    var following = false { didSet { if following { hideShownPhoto() } } }
    /// 0.6 Ghost: a photo shown see-through over the live picture (remote only).
    var ghost: URL?
    var ghostOpacity = 0.35
    @ObservationIgnored private var lastSignal: [String: Date] = [:]
    /// When the open photo last changed (0.9: Bin waits a moment after a change).
    @ObservationIgnored private var shownSince = Date.distantPast
    /// 0.6 Keep or bin: photos kept in this session.
    var kept: Set<UUID> = []
    @ObservationIgnored private let ghostFolder: URL = {
        let u = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Ghost", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }()
    /// Demo picture for screen tests and the guide pictures (no iPhone needed).
    let demo: Bool

    @ObservationIgnored let display = StreamDisplay()
    @ObservationIgnored private let client = RemoteClient()
    @ObservationIgnored private var lastName = UserDefaults.standard.string(forKey: "lastIPhone")
    @ObservationIgnored private var userDisconnected = false
    @ObservationIgnored private let folder: URL = {
        let u = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Received", isDirectory: true)
        try? FileManager.default.removeItem(at: u)  // copies are for this session only
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }()

    init(demo: Bool = false) {
        self.demo = demo
        if !demo, let n = UserDefaults.standard.string(forKey: "ghostName") {
            let u = ghostFolder.appendingPathComponent(n)
            if FileManager.default.fileExists(atPath: u.path) { ghost = u }
        }
        if demo { fillDemo(); return }
        display.onSize = { [weak self] s in self?.videoSize = s }
        display.onNeedKeyFrame = { [weak self] in self?.client.send(.keyFrame) }
        client.onFound = { [weak self] list in self?.foundChanged(list) }
        client.onFrame = { [weak self] kind, data in self?.received(kind, data) }
        client.onConnected = { [weak self] on, name in self?.connectedChanged(on, name) }
        client.browse()
    }

    var connected: Bool { if case .connected = link { true } else { false } }

    func connect(_ f: RemoteClient.Found) {
        userDisconnected = false
        link = .connecting(f.name)
        client.connect(f)
    }

    func disconnect() {
        userDisconnected = true
        client.disconnect()
    }

    func send(_ c: Command) {
        if demo { demoApply(c); return }
        client.send(c)
    }

    /// A Stream Deck key (AMS Deck Mate) pressed a link: amsphoto://shutter, amsphoto://zoom/in …
    func open(_ url: URL) {
        switch PhotoLink.action(url, state: state) {
        case .photos?: showPhotos = true
        case .settings?: showSettings = true
        case let .command(c)?:
            guard connected else { show("Connect your iPhone first"); return }
            if case let .setZoom(z) = c { state.zoom = z }
            if case let .exposureBias(b) = c { state.exposureBias = b }
            send(c)
        case nil: break
        }
    }

    private func foundChanged(_ list: [RemoteClient.Found]) {
        found = list
        // Reconnect by itself to the last iPhone.
        if case .looking = link, !userDisconnected, let last = lastName, let f = list.first(where: { $0.name == last }) {
            connect(f)
        }
    }

    private func connectedChanged(_ on: Bool, _ name: String?) {
        if on, let name {
            link = .connected(name)
            lastName = name
            UserDefaults.standard.set(name, forKey: "lastIPhone")
            #if os(iOS)
            let me = "iPad"
            #else
            let me = "Mac"
            #endif
            client.line?.send(.hello(Hello(deviceName: me, role: .remote)))
            sendOverlays()
            client.send(.keyFrame)
        } else {
            link = .looking
            hadState = false
            display.clear()
            overlay = nil
            hideShownPhoto()
            // Try again by itself after a short drop.
            if !userDisconnected, let n = name, let f = found.first(where: { $0.name == n }) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                    guard let self, case .looking = self.link, !self.userDisconnected else { return }
                    self.connect(f)
                }
            }
        }
    }

    private func sendOverlays() {
        client.send(.overlays(OverlaySet(histogram: helpers.histogram, zebra: helpers.zebra, peaking: helpers.peaking)))
    }

    private func received(_ kind: Wire.Kind, _ data: Data) {
        switch kind {
        case .message:
            switch Wire.decodeMessage(data) {
            case let .state(s)?:
                let old: CameraState? = hadState ? state : nil
                let shots = ShootRules.newShots(old: old, new: s)
                hadState = true
                state = s
                // A photo kept open gives way when the live picture is needed: a countdown, a video,
                // a time-lapse, or a series being taken (0.7).
                // Only at the moment it starts: the photo a series or a timer ends with must stay.
                let busy: (CameraState) -> Bool = { $0.countdown != nil || $0.recording || $0.timelapse.running || $0.series != nil }
                if shownStays, shownPhoto != nil, busy(s), !(old.map(busy) ?? false) { hideShownPhoto() }
                warnIfNeeded(old: old, new: s)
                if shots > 0 { shutterClick(shots) }
            case let .note(t)?: show(t)
            default: break
            }
        case .videoConfig: display.configure(data)
        case .videoFrame: display.show(data)
        case .overlay: overlay = OverlayFrame.decode(data)
        case .photo:
            guard let file = PhotoFile.decode(data) else { return }
            let url = folder.appendingPathComponent(file.name)
            try? file.data.write(to: url)
            photos.insert(Received(name: file.name, url: url), at: 0)
            if saveEverything { save(photos[0]) }
            showBig(photos[0])
        }
    }

    /// A new photo over the live picture: until Close (0.7), or for 2 s. A newer one replaces it.
    private func showBig(_ photo: Received) {
        guard afterPhoto != .off, !state.timelapse.running else { return }
        // Not while the live picture is needed (0.7): a tap or box is being asked for, or a countdown or video runs.
        // The photo is in Photos all the same.
        guard !pickingWhite, !drawingMotion, !following, state.countdown == nil, !state.recording else { return }
        let token = UUID()
        shownToken = token
        shownArrivals += 1
        shownStays = afterPhoto == .stay
        withAnimation(.easeOut(duration: 0.15)) { shownPhoto = photo }
        guard !shownStays else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            guard let self, self.shownToken == token, !self.shownStays else { return }
            withAnimation(.easeIn(duration: 0.4)) { self.shownPhoto = nil }
        }
    }

    /// The arrows in the open photo: another photo of this session takes its place.
    func showNeighbour(_ photo: Received) {
        guard shownStays else { return }
        shownPhoto = photo
    }

    func hideShownPhoto() {
        guard shownPhoto != nil || shownStays else { return }
        shownToken = UUID()
        shownStays = false
        withAnimation(.easeIn(duration: 0.2)) { shownPhoto = nil }
    }

    /// The warning sound and note, once per crossing (back above 20 % battery, or cool again, re-arms it).
    private func warnIfNeeded(old: CameraState?, new: CameraState) {
        if let b = new.battery, b > WarnRules.batteryReset || new.charging { batteryWarned = false }
        var text: String?
        if WarnRules.battery(old: old, new: new), !batteryWarned {
            batteryWarned = true
            text = "iPhone battery \(new.battery ?? WarnRules.batteryLimit) % — plug it in"
        } else if WarnRules.heat(old: old, new: new) {
            text = "iPhone is hot — the live picture is lowered"
        }
        guard let text else { return }
        show(text)
        if warningSounds { WarningSound.play() }
    }

    /// Applies a saved setup: each command in turn.
    func apply(_ setup: Setup) {
        guard connected else { show("Connect your iPhone first"); return }
        for c in setup.commands() { send(c) }
        show("Setup: \(setup.name)")
    }

    /// Sound + white blink, once per photo (a burst spreads them out a little).
    func shutterClick(_ count: Int = 1) {
        for i in 0..<count {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.12) { [weak self] in
                guard let self else { return }
                self.blinks += 1
                if self.shutterSound { ShutterSound.play() }
            }
        }
    }

    func show(_ text: String) {
        note = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in if self?.note == text { self?.note = nil } }
    }

    func save(_ photo: Received) {
        if demo { mark(photo); show("Saved in Photos"); return }
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                Task { @MainActor in self.show("Photos needs your OK: Settings › Privacy › Photos") }
                return
            }
            PHPhotoLibrary.shared().performChanges({
                PHAssetCreationRequest.forAsset().addResource(with: .photo, fileURL: photo.url, options: nil)
            }) { ok, _ in
                Task { @MainActor in
                    if ok { self.mark(photo) }
                    self.show(ok ? "Saved in Photos" : "Could not save in Photos")
                }
            }
        }
    }

    private func mark(_ photo: Received) {
        if let i = photos.firstIndex(where: { $0.id == photo.id }) { photos[i].saved = true }
    }

    // MARK: 0.6 ghost, bin

    /// Copies the photo to its own folder (the photos folder is emptied at each start) and remembers its name.
    func useAsGhost(_ photo: Received) {
        let dest = ghostFolder.appendingPathComponent(photo.name)
        if let old = ghost, old != dest { try? FileManager.default.removeItem(at: old) }
        try? FileManager.default.removeItem(at: dest)
        try? FileManager.default.copyItem(at: photo.url, to: dest)
        ghost = dest
        UserDefaults.standard.set(photo.name, forKey: "ghostName")
        show("Ghost on: the photo shows see-through on the live picture")
    }

    func clearGhost() {
        if let g = ghost { try? FileManager.default.removeItem(at: g) }
        ghost = nil
        UserDefaults.standard.removeObject(forKey: "ghostName")
    }

    /// Removes the copy on this device and tells the iPhone.
    func bin(_ photo: Received) {
        try? FileManager.default.removeItem(at: photo.url)
        photos.removeAll { $0.id == photo.id }
        if shownPhoto?.id == photo.id { shownPhoto = nil }
        send(.binPhotos([photo.name]))
    }

    /// 0.9 Bin in an open photo: its copy here goes and the iPhone is told, as in Sort. The next older photo takes
    /// its place (after the oldest, the one before it); with none left the open photo closes. Returns that photo.
    /// Nothing is binned (the same photo comes back) when the key is only held down, when the press comes
    /// within 0.6 s of the one before or of this photo coming on show (a second press, or a burst photo that
    /// slipped in, must never bin a photo not yet seen), or when the iPhone is not connected and could not be told.
    @discardableResult
    func binAndStep(_ photo: Received) -> Received? {
        guard let i = photos.firstIndex(where: { $0.id == photo.id }) else { return nil }
        let wasOpen = shownStays && shownPhoto?.id == photo.id
        guard fresh("bin", timed: true) else { return photo }
        if wasOpen, !ShootRules.freshPress(sinceLast: Date().timeIntervalSince(shownSince)) { return photo }
        guard connected else { show("Not binned: the iPhone is not connected"); return photo }
        bin(photo)
        let next = ViewerRules.afterBin(index: i, count: photos.count).map { photos[$0] }
        if wasOpen {
            if let next { shownPhoto = next } else { hideShownPhoto() }
        }
        return next
    }

    /// 0.9 The space bar is the shutter: the same as one tap on it (never the hold). A key that is held down
    /// does not take a second photo, and it does nothing while a sheet covers the screen.
    func spaceShutter() {
        #if os(macOS)
        guard fresh("space", timed: false) else { return }
        #else
        guard fresh("space", timed: true) else { return }
        #endif
        guard !Front.covered else { return }
        guard connected else { show("Connect your iPhone first"); return }
        send(.shutter)
    }

    /// A new press of a key or button, not a held key repeating itself. The Mac says which signals are repeats;
    /// `timed` also asks for 0.6 s since the key's last signal (all the iPad has to go by).
    private func fresh(_ key: String, timed: Bool) -> Bool {
        #if os(macOS)
        if let e = NSApp.currentEvent, e.type == .keyDown, e.isARepeat { return false }
        #endif
        guard timed else { return true }
        let now = Date()
        let since = lastSignal[key].map { now.timeIntervalSince($0) }
        lastSignal[key] = now
        return ShootRules.freshPress(sinceLast: since)
    }

    // MARK: demo (invented values, no iPhone)

    private func fillDemo() {
        link = .connected("iPhone")
        var s = CameraState()
        s.lenses = LensRules.buttons(hasUltraWide: true, teleFactors: [5])
        s.zoom = 1; s.minZoom = 0.5; s.maxZoom = 15
        s.battery = 82; s.heat = .normal
        s.livePhotoAvailable = true; s.rawAvailable = true
        s.tilt = 0.4
        s.photosTaken = 3
        s.aspect = 3.0 / 4.0
        s.kind = .normal; s.lightCue = false; s.torchAvailable = true
        s.cheese = false; s.cheeseAvailable = true; s.raiseHand = false
        if ProcessInfo.processInfo.arguments.contains("-demoKinds") {
            s.kind = .hdr; s.series = SeriesProgress(kind: .hdr, taken: 2, total: 3); s.raiseHand = true
        }
        state = s
        videoSize = CGSize(width: 960, height: 1280)
        found = []
        var o = OverlayFrame(width: 4, height: 4)
        o.histogram = (0..<OverlayFrame.bins).map { i in
            let x = Double(i) / Double(OverlayFrame.bins)
            return UInt8(min(255, 40 + 200 * exp(-pow((x - 0.45) / 0.18, 2)) + 120 * exp(-pow((x - 0.85) / 0.06, 2))))
        }
        overlay = o
        // The real picture checks, worked out on the invented picture.
        if let gray = DemoScene.gray(width: 240, height: 320) {
            overlay = Analysis.compute(gray: gray, width: 240, height: 320, set: OverlaySet(histogram: true, zebra: true, peaking: true))
        }
        // Three invented photos for the Photos page.
        for i in 0..<3 {
            let url = folder.appendingPathComponent("AMS-demo-\(i + 1).png")
            if let data = DemoScene.png(width: 600, height: 800, shift: Double(i) * 0.08) {
                try? data.write(to: url)
                photos.append(Received(name: url.lastPathComponent, url: url, saved: i == 2))
            }
        }
        let args = ProcessInfo.processInfo.arguments
        helpers = Helpers()  // the demo always starts from the standard helpers
        if args.contains("-demoShowPhoto"), let first = photos.first { shownPhoto = first; shownStays = true }
        if args.contains("-demoSharp") { helpers.peaking = true }
        if args.contains("-demoShape") { state.shape = .sixteenNine }
        if args.contains("-demoRecording") { state.mode = .video; state.recording = true; state.recordingSeconds = 42 }
        if args.contains("-demoTimelapse") {
            state.mode = .timelapse; state.timelapse.running = true; state.timelapse.taken = 12; state.timelapse.nextIn = 3
        }
        if args.contains("-demoCountdown") { state.timer = 3; state.countdown = 3 }
        if args.contains("-demoPro") {
            state.manual.isoAuto = false; state.manual.iso = 400
            state.manual.shutterAuto = false; state.manual.shutter = 1.0 / 250
        }
        if args.contains("-demo06") {
            state.holdStill = true; state.steadiness = 0.9; state.waitingForStill = false; state.alignShots = true
            state.kind = .normal
            state.motionWatch = MotionWatch(box: Box(x: 0.55, y: 0.30, w: 0.30, h: 0.30), sensitivity: 2)
            state.tracking = Box(x: 0.30, y: 0.45, w: 0.20, h: 0.20)
            state.framingGuide = true
            state.framing = FramingHint(people: 2, text: "All 2 in", allIn: true)
            state.frameRate = 30; state.frameRates = [24, 30, 60, 120, 240]; state.stabilize = true
            state.blur = 0.5; state.blurAvailable = true
            state.binned = 3
            if let first = photos.first { ghost = first.url }
            if args.contains("-demoVideo") { state.mode = .video; state.frameRate = 120 }
        }
        if args.contains("-demoLooking") {
            link = .looking
            found = []
        }
    }

    private func demoApply(_ c: Command) {
        switch c {
        case .shutter:
            if state.mode == .video { state.recording.toggle(); state.recordingSeconds = state.recording ? 42 : 0 }
            else if state.mode == .timelapse { state.timelapse.running.toggle(); state.timelapse.taken = 12; state.timelapse.nextIn = 3 }
            else { state.photosTaken += 1; shutterClick(); show("Photo taken") }
        case let .timedShutter(s): show("Photo in \(s) s")
        case let .setZoom(z): state.zoom = LensRules.clamp(z, min: state.minZoom, max: state.maxZoom)
        case let .mode(m): state.mode = m
        case let .flash(f): state.flash = f
        case let .timer(t): state.timer = t
        case let .burst(b): state.burst = b
        case let .livePhoto(l): state.livePhoto = l
        case let .raw(r): state.raw = r
        case let .exposureBias(b): state.exposureBias = b
        case let .lock(l): state.locked = l
        case let .iso(v): state.manual.isoAuto = v == nil; if let v { state.manual.iso = v }
        case let .shutterSpeed(v): state.manual.shutterAuto = v == nil; if let v { state.manual.shutter = v }
        case let .whiteBalance(v): state.manual.whiteBalanceAuto = v == nil; if let v { state.manual.kelvin = v }
        case let .manualFocus(v): state.manual.focusAuto = v == nil; if let v { state.manual.lensPosition = v }
        case .allAuto: state.manual = ManualState(); state.locked = false; state.exposureBias = 0
        case let .timelapseInterval(s): state.timelapse.interval = s
        case let .aspect(a): state.shape = a
        case let .photoKind(k): state.kind = k
        case let .lightCue(on): state.lightCue = on
        case let .cheese(on): state.cheese = on
        case let .raiseHand(on): state.raiseHand = on
        case let .holdStill(on): state.holdStill = on
        case let .alignShots(on): state.alignShots = on
        case let .motionWatch(w): state.motionWatch = w
        case let .track(x, y): state.tracking = Box(x: x - 0.1, y: y - 0.1, w: 0.2, h: 0.2).clamped
        case .stopTracking: state.tracking = nil
        case let .framingGuide(on):
            state.framingGuide = on
            state.framing = on ? FramingHint(people: 2, text: "All 2 in", allIn: true) : nil
        case let .frameRate(f): state.frameRate = f
        case let .stabilize(on): state.stabilize = on
        case let .blur(b): state.blur = b
        case let .binPhotos(n): state.binned = (state.binned ?? 0) + n.count
        case .deleteBinned, .keepBinned: state.binned = 0
        case .whiteAt: state.manual.whiteBalanceAuto = false; state.manual.kelvin = 5200; show("White balance set from the tapped spot")
        default: break
        }
    }
}

/// Which helpers show over the live picture.
struct Helpers: Codable, Equatable {
    /// Kept for old saved data: false = grid off.
    var grid = true
    var gridKind: GridKind = .thirds
    var level = true
    var peaking = false
    var peakColour: MarkColour = .blue
    var zebra = true
    var histogram = true

    init() {}

    /// Old saved data (no gridKind, no peakColour) still loads.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        grid = try c.decodeIfPresent(Bool.self, forKey: .grid) ?? true
        gridKind = try c.decodeIfPresent(GridKind.self, forKey: .gridKind) ?? .thirds
        level = try c.decodeIfPresent(Bool.self, forKey: .level) ?? true
        peaking = try c.decodeIfPresent(Bool.self, forKey: .peaking) ?? false
        peakColour = try c.decodeIfPresent(MarkColour.self, forKey: .peakColour) ?? .blue
        zebra = try c.decodeIfPresent(Bool.self, forKey: .zebra) ?? true
        histogram = try c.decodeIfPresent(Bool.self, forKey: .histogram) ?? true
    }

    static func load() -> Helpers {
        guard let d = UserDefaults.standard.data(forKey: "helpers"), let h = try? JSONDecoder().decode(Helpers.self, from: d) else { return Helpers() }
        return h
    }

    func save() { UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: "helpers") }
}

/// The warning sound (low battery, hot iPhone).
enum WarningSound {
    #if os(macOS)
    static func play() { NSSound(named: "Basso")?.play() }
    #else
    static func play() { AudioServicesPlaySystemSound(1073) }
    #endif
}

/// The shutter click on the iPad (the system camera sound) and the Mac (the screenshot sound).
enum ShutterSound {
    #if os(macOS)
    private static let sound: NSSound? =
        NSSound(contentsOfFile: "/System/Library/Components/CoreAudio.component/Contents/SharedSupport/SystemSounds/system/Grab.aif", byReference: true)
        ?? NSSound(named: "Tink")
    static func play() { sound?.stop(); sound?.play() }
    #else
    static func play() { AudioServicesPlaySystemSound(1108) }
    #endif
}
