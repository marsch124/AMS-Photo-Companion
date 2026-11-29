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
