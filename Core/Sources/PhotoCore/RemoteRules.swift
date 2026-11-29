import Foundation

/// Which lines the grid on the remote's live picture draws.
public enum GridKind: String, Codable, CaseIterable, Sendable {
    case thirds, golden, cross

    public var title: String {
        switch self { case .thirds: "Thirds"; case .golden: "Golden"; case .cross: "Cross" }
    }

    /// Line positions as fractions 0…1, used for both axes. A cross returns just the centre.
    public static func lines(_ kind: GridKind) -> [Double] {
        switch kind {
        case .thirds: [1.0 / 3.0, 2.0 / 3.0]
        case .golden: [0.382, 0.618]
        case .cross: [0.5]
        }
    }
}

/// The colour of the sharpness marks.
public enum MarkColour: String, Codable, CaseIterable, Sendable {
    case blue, white, red, yellow
    public var title: String {
        switch self { case .blue: "Blue"; case .white: "White"; case .red: "Red"; case .yellow: "Yellow" }
    }
}

/// A saved setup: a name and the camera choices it brings back.
public struct Setup: Codable, Identifiable, Equatable, Sendable {
    public var id = UUID()
    public var name: String
    public var mode: CaptureMode
    public var kind: PhotoKind
    public var flash: FlashMode
    public var timer: Int
    public var burst: Bool
    public var livePhoto: Bool
    public var raw: Bool
    public var shape: AspectRatio
    public var zoom: Double
    public var exposureBias: Float

    public init(name: String, mode: CaptureMode = .photo, kind: PhotoKind = .normal, flash: FlashMode = .off, timer: Int = 0,
                burst: Bool = false, livePhoto: Bool = false, raw: Bool = false, shape: AspectRatio = .fourThree,
                zoom: Double = 1, exposureBias: Float = 0) {
        self.name = name; self.mode = mode; self.kind = kind; self.flash = flash; self.timer = timer
        self.burst = burst; self.livePhoto = livePhoto; self.raw = raw; self.shape = shape
        self.zoom = zoom; self.exposureBias = exposureBias
    }

    public init(name: String, from state: CameraState) {
        self.init(name: name, mode: state.mode, kind: state.kind ?? .normal, flash: state.flash, timer: state.timer,
                  burst: state.burst, livePhoto: state.livePhoto, raw: state.raw, shape: state.shape,
                  zoom: state.zoom, exposureBias: state.exposureBias)
    }

    /// What to send to apply it: the mode first, the photo kind only for photos, then the rest.
    public func commands() -> [Command] {
        var out: [Command] = [.mode(mode)]
        if mode == .photo { out.append(.photoKind(kind)) }
        out += [.flash(flash), .timer(timer), .burst(burst), .livePhoto(livePhoto), .raw(raw),
                .aspect(shape), .setZoom(zoom), .exposureBias(exposureBias)]
        return out
    }

    /// The three the app starts with.
    public static let starters: [Setup] = [
        Setup(name: "Close-up", kind: .focusStack, timer: 3, shape: .square, zoom: 2),
        Setup(name: "Night", kind: .night, flash: .off, timer: 3),
        Setup(name: "Portrait", kind: .normal, livePhoto: true, shape: .fourThree, zoom: 2),
    ]
}

/// When the remote warns about the iPhone (the sound plays once per crossing).
public enum WarnRules {
    public static let batteryLimit = 15
    /// Above this the battery warning may come again.
    public static let batteryReset = 20

    /// The battery just went to the limit or below, not charging.
    public static func battery(old: CameraState?, new: CameraState) -> Bool {
        guard let n = new.battery, n <= batteryLimit, !new.charging else { return false }
        guard let old, let o = old.battery else { return true }
        return o > batteryLimit || old.charging
    }

    /// The iPhone just became hot (serious or critical) from normal or fair.
    public static func heat(old: CameraState?, new: CameraState) -> Bool {
        guard new.heat.isHot else { return false }
        return !(old?.heat.isHot ?? false)
    }
}
