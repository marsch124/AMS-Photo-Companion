import Foundation

/// Lens buttons and zoom numbers.
public enum LensRules {
    /// "0.5", "1×", "2", "5" — the chosen one gets the ×, as on Apple's camera.
    public static func label(_ factor: Double, selected: Bool = false) -> String {
        let text = factor < 1 ? String(format: "%.1f", factor).replacingOccurrences(of: "0.", with: ".")
            : factor == factor.rounded() ? String(Int(factor)) : String(format: "%.1f", factor)
        return selected ? text + "×" : text
    }

    /// The buttons for an iPhone: 0.5 when it has an ultra-wide lens, always 1 and 2 (2 is a crop of the main lens),
    /// then each telephoto lens. Sorted, no doubles.
    public static func buttons(hasUltraWide: Bool, teleFactors: [Double]) -> [Lens] {
        var f: Set<Double> = [1, 2]
        if hasUltraWide { f.insert(0.5) }
        for t in teleFactors where t > 1 { f.insert((t * 10).rounded() / 10) }
        return f.sorted().map(Lens.init(factor:))
    }

    /// The button that belongs to a zoom: the biggest button not above it.
    public static func selected(zoom: Double, in lenses: [Lens]) -> Lens? {
        lenses.last(where: { $0.factor <= zoom + 0.05 }) ?? lenses.first
    }

    /// Camera zoom number from the zoom the buttons show. On iPhones with an ultra-wide lens
    /// the camera's own 1 is the ultra-wide, so the button's 1 is the camera's 2.
    public static func deviceZoom(display: Double, multiplier: Double) -> Double {
        display / max(multiplier, 0.01)
    }

    public static func clamp(_ zoom: Double, min lo: Double, max hi: Double) -> Double {
        Swift.min(Swift.max(zoom, lo), hi)
    }
}

/// Shutter speed, ISO and white balance steps for the Pro panel.
public enum ProRules {
    /// The usual full and third stops photographers know, slowest last.
    public static let shutterStops: [Double] = [
        8000, 6400, 5000, 4000, 3200, 2500, 2000, 1600, 1250, 1000, 800, 640, 500, 400, 320, 250, 200, 160,
        125, 100, 80, 60, 50, 40, 30, 25, 20, 15, 13, 10, 8, 6, 5, 4, 3, 2,
    ].map { 1 / $0 } + [0.5, 1]

    /// The stops this camera can do.
    public static func shutterStops(in range: ClosedRange<Double>) -> [Double] {
        let s = shutterStops.filter { $0 >= range.lowerBound * 0.999 && $0 <= range.upperBound * 1.001 }
        return s.isEmpty ? [range.lowerBound] : s
    }

    /// "1/250", "1/2", "1 s".
    public static func shutterText(_ seconds: Double) -> String {
        if seconds >= 0.99 { return String(format: "%.0f s", seconds) }
        if seconds >= 0.3 { return String(format: "%.1f s", seconds) }
        return "1/\(Int((1 / seconds).rounded()))"
    }

    public static func isoText(_ iso: Float) -> String { "ISO \(Int(iso.rounded()))" }

    public static let kelvinRange: ClosedRange<Float> = 2500...9000
    public static func kelvinText(_ k: Float) -> String { "\(Int((k / 50).rounded() * 50)) K" }

    /// The brighter/darker number: "+0.7", "0", "−1.3".
    public static func biasText(_ bias: Float) -> String {
        let r = (bias * 10).rounded() / 10
        if r == 0 { return "0" }
        return (r > 0 ? "+" : "−") + String(format: "%.1f", abs(r))
    }

    /// "Near" … "Far" for the focus slider.
    public static func focusText(_ position: Float) -> String {
        switch position {
        case ..<0.15: "Very close"
        case ..<0.45: "Close"
        case ..<0.8: "Middle"
        default: "Far"
        }
    }
}

/// Timer and time-lapse choices.
public enum ShootRules {
    public static let timers = [0, 3, 10]
    /// Holding the shutter (on the screen or on the Stream Deck's Shutter key) takes the shot after this many seconds,
    /// whatever the timer is set to. A short press still follows the timer.
    public static let holdTimer = 3
    public static let timelapseIntervals: [Double] = [2, 5, 10, 30, 60, 300]
    public static let burstCount = 10

    /// How many shutter clicks (sound + blink) the remote owes between two states from the iPhone.
    /// The first state after connecting never clicks. An iPhone without `clicks` (before 0.4) falls back to photos taken.
    public static func newShots(old: CameraState?, new: CameraState) -> Int {
        guard let old else { return 0 }
        if let n = new.clicks {
            guard let o = old.clicks else { return 0 }
            return max(0, min(n - o, burstCount))
        }
        return max(0, min(new.photosTaken - old.photosTaken, burstCount))
    }

    /// 0.9 The space bar as the shutter: a key held down keeps signalling. Only a signal that comes this long
    /// after the one before counts as a new press (used where the system cannot say "this is a repeat").
    public static let keyGap = 0.6
    public static func freshPress(sinceLast: Double?) -> Bool {
        guard let sinceLast else { return true }
        return sinceLast >= keyGap
    }

    public static func intervalText(_ s: Double) -> String {
        s < 60 ? "every \(Int(s)) s" : "every \(Int(s / 60)) min"
    }

    public static func timerText(_ s: Int) -> String { s == 0 ? "Timer off" : "\(s) s timer" }

    /// "0:07", "1:05:09" for the recording clock.
    public static func clock(_ seconds: Int) -> String {
        let h = seconds / 3600, m = seconds / 60 % 60, s = seconds % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }
}

/// Where a tap on the upright picture lands on the camera sensor.
public enum PointRules {
    /// The picture is the sensor image turned `angle` degrees clockwise (0, 90, 180, 270).
    /// Returns the sensor point (0…1) for a point of the upright picture.
    public static func sensorPoint(x: Double, y: Double, rotation angle: Double) -> (x: Double, y: Double) {
        let a = ((Int(angle.rounded()) % 360) + 360) % 360
        let p: (Double, Double)
        switch a {
        case 90: p = (y, 1 - x)
        case 180: p = (1 - x, 1 - y)
        case 270: p = (1 - y, x)
        default: p = (x, y)
        }
        return (min(max(p.0, 0), 1), min(max(p.1, 0), 1))
    }
}

/// The spirit level.
public enum LevelRules {
    /// How far the iPhone leans away from the nearest straight position, in degrees (−45…45),
    /// from the gravity seen by the iPhone (x to the right, y up the screen).
    public static func tilt(gravityX gx: Double, gravityY gy: Double) -> Double? {
        guard hypot(gx, gy) > 0.3 else { return nil } // lying flat: no horizon to show
        var deg = atan2(gx, -gy) * 180 / .pi           // 0 when standing upright
        deg = deg.truncatingRemainder(dividingBy: 90)
        if deg > 45 { deg -= 90 }
        if deg < -45 { deg += 90 }
        return deg
    }

    /// Straight enough to show the level in green.
    public static func isLevel(_ tilt: Double) -> Bool { abs(tilt) < 1 }
}

/// A photo sent from the iPhone: its file name and its bytes.
public struct PhotoFile: Equatable, Sendable {
    public var name: String
    public var data: Data
    public init(name: String, data: Data) { self.name = name; self.data = data }

    /// 2 bytes name length, the name, then the file.
    public func encoded() -> Data {
        let n = Data(name.utf8.prefix(500))
        var out = Data(UInt16(n.count).bigEndianBytes)
        out.append(n); out.append(data)
        return out
    }

    public static func decode(_ payload: Data) -> PhotoFile? {
        let b = [UInt8](payload.prefix(2))
        guard b.count == 2 else { return nil }
        let len = Int(b[0]) << 8 | Int(b[1])
        guard payload.count >= 2 + len else { return nil }
        let start = payload.startIndex
        let name = String(decoding: payload[(start + 2)..<(start + 2 + len)], as: UTF8.self)
        return PhotoFile(name: name, data: Data(payload[(start + 2 + len)...]))
    }
}

/// HDR, focus stack and night series (0.5).
public enum SeriesRules {
    /// HDR: three shots, 2 stops darker, as metered, 2 stops brighter.
    public static let hdrBiases: [Float] = [-2, 0, 2]
    public static let stackCount = 5
    /// How far a focus stack reaches either side of where it is focused (lens position 0 = closest, 1 = far).
    public static let stackSpan: Float = 0.16
    public static let nightCount = 8
    /// The longest single night shot; longer blurs without a stand.
    public static let nightLongest: Double = 0.25

    public static func count(_ kind: PhotoKind) -> Int {
        switch kind { case .normal: 1; case .hdr: hdrBiases.count; case .focusStack: stackCount; case .night: nightCount }
    }

    /// Lens positions for a focus stack, near to far, centred on `center` and kept inside 0…1.
    public static func stackPositions(center: Float, count: Int = stackCount, span: Float = stackSpan) -> [Float] {
        guard count > 1 else { return [min(max(center, 0), 1)] }
        var lo = center - span, hi = center + span
        if lo < 0 { hi -= lo; lo = 0 }
        if hi > 1 { lo -= hi - 1; hi = 1 }
        lo = max(lo, 0)
        return (0..<count).map { lo + (hi - lo) * Float($0) / Float(count - 1) }
    }

    /// Night: each shot as long as allowed (at most `nightLongest`), the ISO lowered so the brightness stays.
    /// Returns (seconds, iso) — the iso kept inside the range.
    public static func nightExposure(seconds: Double, iso: Float, longest: Double, isoRange: ClosedRange<Float>) -> (Double, Float) {
        let t = max(seconds, min(longest, nightLongest))
        let wanted = iso * Float(seconds / t)
        return (t, min(max(wanted, isoRange.lowerBound), isoRange.upperBound))
    }
}

/// Saying "cheese" (0.5).
public enum CheeseRules {
    /// True when the heard words end in "cheese" (as a word: "cheesecake" does not count).
    public static func heard(_ text: String) -> Bool {
        let words = text.lowercased().split { !$0.isLetter }
        return words.last == "cheese" || words.last == "cheeses"
    }
    /// After a shot, "cheese" is ignored this long (the same word heard twice).
    public static let pause: Double = 3
}

/// Raising an open hand (0.5). Points are in picture space, y up (as Vision gives them), 0…1.
public enum HandRules {
    public struct Point: Sendable { public var x, y: Double; public init(_ x: Double, _ y: Double) { self.x = x; self.y = y } }
    /// Each finger as (knuckle, tip). An open hand held up: at least 4 fingers point up from their knuckle,
    /// all tips above the wrist.
    public static func isRaisedOpenHand(wrist: Point, fingers: [(knuckle: Point, tip: Point)]) -> Bool {
        let up = fingers.filter { f in
            f.tip.y > f.knuckle.y && f.tip.y > wrist.y &&
            hypot(f.tip.x - wrist.x, f.tip.y - wrist.y) > hypot(f.knuckle.x - wrist.x, f.knuckle.y - wrist.y) * 1.15
        }
        return up.count >= 4
    }
    /// The hand must be seen this many checks in a row (about half a second) before the timer starts.
    public static let seenInARow = 3
    /// After the timer starts, hands are ignored this long.
    public static let pause: Double = 6
}

/// Tap something white (0.5): new white balance gains from the colour of the tapped patch.
public enum WhiteRules {
    /// `current` are the camera's gains now, `patch` the average red, green, blue (0…1) of the tapped place.
    /// The new gains make the patch grey; the smallest gain is 1, none above `maxGain`. Nil when the patch is too dark.
    public static func gains(current: (r: Float, g: Float, b: Float), patch: (r: Float, g: Float, b: Float), maxGain: Float)
        -> (r: Float, g: Float, b: Float)? {
        guard patch.r > 0.04, patch.g > 0.04, patch.b > 0.04 else { return nil }
        var r = current.r * patch.g / patch.r
        var g = current.g
        var b = current.b * patch.g / patch.b
        let low = min(r, g, b)
        r /= low; g /= low; b /= low
        return (min(r, maxGain), min(g, maxGain), min(b, maxGain))
    }
}
