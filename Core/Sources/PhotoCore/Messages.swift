import Foundation

/// How the iPhone (the camera) and the iPad or Mac (the remote) talk.
/// Every piece on the wire is one frame: 1 byte kind, 4 bytes length (big-endian), then the payload.
public enum Wire {
    /// The Bonjour name both sides look for. Must match NSBonjourServices in Info.plist.
    public static let serviceType = "_amsphoto._tcp"
    /// Bumped when an older app could no longer understand a newer one.
    public static let protocolVersion = 1
    public static let headerSize = 5
    /// Nothing bigger is ever accepted (a RAW-sized photo is ~80 MB).
    public static let maxPayload = 200 * 1024 * 1024

    public enum Kind: UInt8, Sendable {
        case message = 1      // JSON: Message
        case videoConfig = 2  // H.264 parameter sets (SPS, PPS)
        case videoFrame = 3   // one H.264 frame, length-prefixed NAL units
        case overlay = 4      // OverlayFrame.encoded()
        case photo = 5        // PhotoFile.encoded()
    }

    public static func frame(_ kind: Kind, _ payload: Data) -> Data {
        var out = Data(capacity: headerSize + payload.count)
        out.append(kind.rawValue)
        out.append(contentsOf: UInt32(payload.count).bigEndianBytes)
        out.append(payload)
        return out
    }

    /// Reads a 5-byte header. Nil when the bytes are not a valid header.
    public static func header(_ bytes: Data) -> (kind: Kind, length: Int)? {
        guard bytes.count >= headerSize else { return nil }
        let b = [UInt8](bytes.prefix(headerSize))
        guard let kind = Kind(rawValue: b[0]) else { return nil }
        let length = Int(b[1]) << 24 | Int(b[2]) << 16 | Int(b[3]) << 8 | Int(b[4])
        guard length <= maxPayload else { return nil }
        return (kind, length)
    }

    public static func encode(_ message: Message) -> Data {
        frame(.message, (try? JSONEncoder().encode(message)) ?? Data())
    }

    public static func decodeMessage(_ payload: Data) -> Message? {
        try? JSONDecoder().decode(Message.self, from: payload)
    }

    /// H.264 parameter sets: count byte, then for each a 2-byte length and the bytes.
    public static func encodeParameterSets(_ sets: [Data]) -> Data {
        var out = Data([UInt8(sets.count)])
        for s in sets {
            out.append(contentsOf: UInt16(s.count).bigEndianBytes)
            out.append(s)
        }
        return out
    }

    public static func decodeParameterSets(_ data: Data) -> [Data]? {
        let b = [UInt8](data)
        guard let n = b.first else { return nil }
        var i = 1, out: [Data] = []
        for _ in 0..<n {
            guard i + 2 <= b.count else { return nil }
            let len = Int(b[i]) << 8 | Int(b[i + 1]); i += 2
            guard i + len <= b.count else { return nil }
            out.append(Data(b[i..<i + len])); i += len
        }
        return out
    }

    /// A video frame: 1 byte (1 = key frame), 8 bytes time in microseconds, then the frame bytes.
    public static func encodeVideoFrame(keyFrame: Bool, micros: UInt64, data: Data) -> Data {
        var out = Data([keyFrame ? 1 : 0])
        out.append(contentsOf: micros.bigEndianBytes)
        out.append(data)
        return out
    }

    public static func decodeVideoFrame(_ payload: Data) -> (keyFrame: Bool, micros: UInt64, data: Data)? {
        guard payload.count > 9 else { return nil }
        let b = [UInt8](payload.prefix(9))
        var micros: UInt64 = 0
        for i in 1...8 { micros = micros << 8 | UInt64(b[i]) }
        return (b[0] == 1, micros, payload.dropFirst(9))
    }
}

extension FixedWidthInteger {
    var bigEndianBytes: [UInt8] { withUnsafeBytes(of: bigEndian) { Array($0) } }
}

/// Everything sent as JSON.
public enum Message: Codable, Equatable, Sendable {
    case hello(Hello)
    case state(CameraState)
    case command(Command)
    /// A short line the other side shows for a few seconds ("Saved in the iPhone's Photos").
    case note(String)
}

public struct Hello: Codable, Equatable, Sendable {
    public var version: Int
    public var deviceName: String
    public var role: Role
    public init(version: Int = Wire.protocolVersion, deviceName: String, role: Role) {
        self.version = version; self.deviceName = deviceName; self.role = role
    }
}

public enum Role: String, Codable, Sendable { case camera, remote }

public enum CaptureMode: String, Codable, CaseIterable, Sendable {
    case photo, video, timelapse
    public var title: String {
        switch self { case .photo: "Photo"; case .video: "Video"; case .timelapse: "Time-lapse" }
    }
}

public enum FlashMode: String, Codable, CaseIterable, Sendable {
    case off, auto, on
    public var title: String {
        switch self { case .off: "Flash off"; case .auto: "Flash auto"; case .on: "Flash on" }
    }
}

public enum Heat: String, Codable, Sendable {
    case normal, fair, serious, critical
    public var title: String {
        switch self { case .normal: "Cool"; case .fair: "Warm"; case .serious: "Hot"; case .critical: "Too hot" }
    }
    /// From "serious" on the iPhone lowers the live picture to keep going.
    public var isHot: Bool { self == .serious || self == .critical }
}

/// What the remote asks the camera to do.
public enum Command: Codable, Equatable, Sendable {
    /// Photo: take it (after the timer). Video and time-lapse: start, or stop when running.
    case shutter
    /// The shutter, held: like `shutter`, but after this many seconds whatever the timer says (0.3).
    case timedShutter(Int)
    case cancelCountdown
    /// The zoom as the buttons show it: 0.5, 1, 2, 5 …
    case setZoom(Double)
    /// Focus and exposure at a point of the upright picture (0…1 from top left).
    case focus(x: Double, y: Double)
    case lock(Bool)
    case exposureBias(Float)
    case mode(CaptureMode)
    case flash(FlashMode)
    case timer(Int)
    case burst(Bool)
    case livePhoto(Bool)
    case raw(Bool)
    /// nil = automatic.
    case iso(Float?)
    case shutterSpeed(Double?)
    case whiteBalance(Float?)
    case manualFocus(Float?)
    case allAuto
    case timelapseInterval(Double)
    case overlays(OverlaySet)
    case keyFrame
    /// The picture shape for photos (0.2).
    case aspect(AspectRatio)
    /// 0.5: normal, HDR, focus stack or night.
    case photoKind(PhotoKind)
    /// 0.5: the iPhone's light blinks during the countdown, as a "smile" cue.
    case lightCue(Bool)
    /// 0.5: saying "cheese" near the iPhone takes the photo.
    case cheese(Bool)
    /// 0.5: raising an open hand in front of the iPhone starts a 3-second timer.
    case raiseHand(Bool)
    /// 0.5: set the white balance from the thing at this point of the upright picture (0…1 from top left).
    case whiteAt(x: Double, y: Double)
    /// 0.6: HDR, stack and night wait (up to 3 s) until the iPhone is held still.
    case holdStill(Bool)
    /// 0.6: line the shots of a series up before merging, so it works without a stand.
    case alignShots(Bool)
    /// 0.6: watch this box of the upright picture; something moving in it takes the photo. nil = stop watching.
    case motionWatch(MotionWatch?)
    /// 0.6: focus follows the thing at this point of the upright picture.
    case track(x: Double, y: Double)
    case stopTracking
    /// 0.6: the iPhone says out loud how the people in front of it should move to be in the picture.
    case framingGuide(Bool)
    /// 0.6: video frames per second: 24, 30, 60; 120 and 240 = slow motion.
    case frameRate(Int)
    /// 0.6: steadier video (the iPhone's own stabilisation).
    case stabilize(Bool)
    /// 0.6: background blur for photos; nil = off, 0…1 = strength.
    case blur(Double?)
    /// 0.6: these photos (by file name) were binned on the iPad or Mac; the iPhone offers to delete them.
    case binPhotos([String])
    /// 0.6: delete the binned photos on the iPhone now (the iPhone itself asks once more).
    case deleteBinned
    /// 0.6: forget the binned list, keep the photos.
    case keepBinned
}

/// A box of the upright picture (0…1 from top left).
public struct Box: Codable, Equatable, Sendable {
    public var x: Double, y: Double, w: Double, h: Double
    public init(x: Double, y: Double, w: Double, h: Double) { self.x = x; self.y = y; self.w = w; self.h = h }
    public var centerX: Double { x + w / 2 }
    public var centerY: Double { y + h / 2 }
    /// Kept inside the picture, at least 5 % big.
    public var clamped: Box {
        let w2 = min(max(w, 0.05), 1), h2 = min(max(h, 0.05), 1)
        return Box(x: min(max(x, 0), 1 - w2), y: min(max(y, 0), 1 - h2), w: w2, h: h2)
    }
}

/// The movement shutter (0.6): a box and how little movement sets it off.
public struct MotionWatch: Codable, Equatable, Sendable {
    public var box: Box
    /// 1 = only big movement, 2 = normal, 3 = the smallest movement.
    public var sensitivity: Int
    public init(box: Box, sensitivity: Int = 2) { self.box = box; self.sensitivity = sensitivity }
}

/// What the framing guide says (0.6).
public struct FramingHint: Codable, Equatable, Sendable {
    public var people: Int
    /// "Step left", "Closer", "All in" …
    public var text: String
    /// True when everyone is in and nothing needs to move.
    public var allIn: Bool
    public init(people: Int, text: String, allIn: Bool) { self.people = people; self.text = text; self.allIn = allIn }
}

/// How a photo is made (0.5). Everything but normal takes several shots and merges them on the iPhone.
public enum PhotoKind: String, Codable, CaseIterable, Sendable {
    case normal, hdr, focusStack, night
    public var title: String {
        switch self { case .normal: "Normal"; case .hdr: "HDR"; case .focusStack: "Focus stack"; case .night: "Night" }
    }
    /// The word under the button.
    public var short: String {
        switch self { case .normal: "Normal"; case .hdr: "HDR"; case .focusStack: "Stack"; case .night: "Night" }
    }
    public var symbol: String {
        switch self {
        case .normal: "camera"
        case .hdr: "circle.lefthalf.filled"
        case .focusStack: "square.stack.3d.down.right"
        case .night: "moon.stars"
        }
    }
    /// One line on what it does, for the menu and the guide.
    public var explain: String {
        switch self {
        case .normal: "One photo."
        case .hdr: "3 photos, dark to bright, merged: no burnt sky, no black shadows."
        case .focusStack: "5 photos focused near to far, merged: a close-up sharp front to back."
        case .night: "8 photos merged: much less grain in the dark."
        }
    }
    /// Burst, Live Photo, RAW and flash only go with a normal photo.
    public var isSeries: Bool { self != .normal }
}

/// A series (HDR, focus stack, night) running on the iPhone: "HDR 2 of 3", then "Merging…".
public struct SeriesProgress: Codable, Equatable, Sendable {
    public var kind: PhotoKind
    public var taken: Int
    public var total: Int
    public var merging: Bool
    public init(kind: PhotoKind, taken: Int, total: Int, merging: Bool = false) {
        self.kind = kind; self.taken = taken; self.total = total; self.merging = merging
    }
    public var text: String { merging ? "\(kind.title): merging…" : "\(kind.title) \(taken) of \(total)" }
}

/// Which picture checks the camera should work out and send.
public struct OverlaySet: Codable, Equatable, Sendable {
    public var histogram: Bool
    public var zebra: Bool
    public var peaking: Bool
    public init(histogram: Bool = true, zebra: Bool = true, peaking: Bool = false) {
        self.histogram = histogram; self.zebra = zebra; self.peaking = peaking
    }
    public var any: Bool { histogram || zebra || peaking }
}

/// One lens button.
public struct Lens: Codable, Equatable, Sendable, Hashable {
    /// The number on the button: 0.5, 1, 2, 5.
    public var factor: Double
    public init(factor: Double) { self.factor = factor }
    public var label: String { LensRules.label(factor) }
}

/// The pro values. Each has its own "automatic" switch.
public struct ManualState: Codable, Equatable, Sendable {
    public var isoAuto = true
    public var iso: Float = 100
    public var isoRange: ClosedRange<Float> = 32...3200
    public var shutterAuto = true
    public var shutter: Double = 1.0 / 125
    public var shutterRange: ClosedRange<Double> = (1.0 / 8000)...1.0
    public var whiteBalanceAuto = true
    public var kelvin: Float = 5500
    public var focusAuto = true
    /// 0 = closest, 1 = far away.
    public var lensPosition: Float = 0.5
    public init() {}
    public var allAuto: Bool { isoAuto && shutterAuto && whiteBalanceAuto && focusAuto }
}

public struct TimelapseState: Codable, Equatable, Sendable {
    public var interval: Double = 5
    public var running = false
    public var taken = 0
    public var nextIn: Int? = nil
    public init() {}
}

/// Everything the remote shows about the camera. Sent by the iPhone whenever something changes.
public struct CameraState: Codable, Equatable, Sendable {
    public var deviceName = "iPhone"
    public var lenses: [Lens] = [Lens(factor: 1), Lens(factor: 2)]
    public var zoom: Double = 1
    public var minZoom: Double = 1
    public var maxZoom: Double = 10
    public var mode: CaptureMode = .photo
    public var flash: FlashMode = .off
    public var flashAvailable = true
    public var timer = 0
    public var burst = false
    public var livePhoto = false
    public var livePhotoAvailable = false
    public var raw = false
    public var rawAvailable = false
    public var exposureBias: Float = 0
    public var biasRange: ClosedRange<Float> = -3...3
    public var locked = false
    public var manual = ManualState()
    public var recording = false
    public var recordingSeconds = 0
    public var countdown: Int? = nil
    public var timelapse = TimelapseState()
    /// 0…100, nil when unknown.
    public var battery: Int? = nil
    public var charging = false
    public var heat: Heat = .normal
    /// Degrees the iPhone leans away from straight; nil when unknown.
    public var tilt: Double? = nil
    public var photosTaken = 0
    /// Counts the moments the iPhone took a picture (0.4) — the remote clicks and blinks on each.
    /// Optional so an older iPhone (no field) still talks to a newer remote.
    public var clicks: Int? = nil
    // 0.5 — all optional, so an older iPhone still talks to a newer remote.
    public var kind: PhotoKind? = nil
    public var series: SeriesProgress? = nil
    public var lightCue: Bool? = nil
    public var torchAvailable: Bool? = nil
    public var cheese: Bool? = nil
    /// "Listening for cheese" fails without the microphone or speech OK.
    public var cheeseAvailable: Bool? = nil
    public var raiseHand: Bool? = nil
    /// The iPads and Macs connected right now (two can steer at once).
    public var remotes: [String]? = nil
    // 0.6 — all optional too.
    public var holdStill: Bool? = nil
    /// 0 = shaking, 1 = perfectly still.
    public var steadiness: Double? = nil
    /// True while a series waits for the iPhone to be still.
    public var waitingForStill: Bool? = nil
    public var alignShots: Bool? = nil
    public var motionWatch: MotionWatch? = nil
    /// The box focus follows, in the upright picture; nil = not following.
    public var tracking: Box? = nil
    public var framingGuide: Bool? = nil
    public var framing: FramingHint? = nil
    public var frameRate: Int? = nil
    /// The frame rates this iPhone's lens can do.
    public var frameRates: [Int]? = nil
    public var stabilize: Bool? = nil
    public var blur: Double? = nil
    public var blurAvailable: Bool? = nil
    /// How many photos wait on the iPhone to be deleted after binning on the iPad or Mac.
    public var binned: Int? = nil
    /// Width ÷ height of the live picture.
    public var aspect: Double = 3.0 / 4.0
    /// The picture shape photos are cut to (0.2).
    public var shape: AspectRatio = .fourThree
    public init() {}
}
