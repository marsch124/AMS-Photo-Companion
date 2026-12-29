import Foundation

/// Hold-still meter (0.6): how still the iPhone is, from the gyroscope.
public enum StillRules {
    /// Turning speed (radians per second, length of the gyro vector) at which the meter reads 0.
    public static let shaky: Double = 0.35
    /// The meter must read at least this for a series to start.
    public static let stillEnough: Double = 0.8
    /// A series waits at most this long for "still", then goes ahead anyway.
    public static let longestWait: Double = 3

    /// 0 = shaking, 1 = perfectly still.
    public static func steadiness(rotationRate: Double) -> Double {
        max(0, min(1, 1 - abs(rotationRate) / shaky))
    }

    /// Smoothed: the new reading counts a quarter, so one jolt does not jump the meter.
    public static func smoothed(previous: Double, reading: Double) -> Double {
        previous * 0.75 + reading * 0.25
    }

    /// The word under the meter.
    public static func word(_ steadiness: Double) -> String {
        steadiness >= stillEnough ? "Still" : steadiness >= 0.5 ? "Nearly still" : "Moving"
    }
}

/// Movement shutter (0.6): compares two small grey pictures inside the watched box.
public enum MotionRules {
    /// How much of the box must change (share of its pixels) per sensitivity 1, 2, 3.
    public static func share(sensitivity: Int) -> Double {
        switch sensitivity { case ...1: 0.12; case 2: 0.05; default: 0.02 }
    }
    /// A pixel counts as changed when its brightness moves by more than this (0…255).
    public static let pixelStep = 28
    /// After a shot, movement is ignored this long.
    public static let pause: Double = 3

    /// `previous` and `current` are grey pictures (one byte per pixel, row by row) of the same size.
    /// True when enough of the box changed.
    public static func moved(previous: [UInt8], current: [UInt8], width: Int, height: Int, box: Box, sensitivity: Int) -> Bool {
        guard previous.count == width * height, current.count == width * height, width > 0, height > 0 else { return false }
        let b = box.clamped
        let x0 = Int(b.x * Double(width)), x1 = max(x0 + 1, min(width, Int((b.x + b.w) * Double(width))))
        let y0 = Int(b.y * Double(height)), y1 = max(y0 + 1, min(height, Int((b.y + b.h) * Double(height))))
        var changed = 0, total = 0
        for y in y0..<y1 {
            let row = y * width
            for x in x0..<x1 {
                total += 1
                if abs(Int(previous[row + x]) - Int(current[row + x])) > pixelStep { changed += 1 }
            }
        }
        guard total > 0 else { return false }
        return Double(changed) / Double(total) >= share(sensitivity: sensitivity)
    }

    /// The word for each sensitivity.
    public static func title(_ sensitivity: Int) -> String {
        switch sensitivity { case ...1: "Big movement"; case 2: "Normal"; default: "Smallest movement" }
    }
}

/// Framing guide (0.6): what to tell the people in front of the iPhone. Boxes are in the upright picture, 0…1 from top left,
/// as seen from the iPhone — so "step left" is the people's own left when they face the iPhone.
public enum FramingRules {
    /// Nobody nearer to an edge than this.
    public static let margin: Double = 0.06
    /// The group should fill at least this much of the width.
    public static let smallest: Double = 0.25

    public static func hint(faces: [Box]) -> FramingHint {
        guard !faces.isEmpty else { return FramingHint(people: 0, text: "Nobody in the picture", allIn: false) }
        let left = faces.map(\.x).min()!, right = faces.map { $0.x + $0.w }.max()!
        let top = faces.map(\.y).min()!
        let n = faces.count
        // The picture is not mirrored: something on the picture's left is on the people's right.
        if left < margin && right > 1 - margin { return FramingHint(people: n, text: "Step back", allIn: false) }
        if left < margin { return FramingHint(people: n, text: "Step left", allIn: false) }
        if right > 1 - margin { return FramingHint(people: n, text: "Step right", allIn: false) }
        if top < margin { return FramingHint(people: n, text: "Lower the iPhone or step back", allIn: false) }
        // Faces are about a fifth of a person's width; the group's faces spread less than the bodies.
        if right - left < smallest / 2 && faces.map(\.w).max()! < 0.06 { return FramingHint(people: n, text: "Come closer", allIn: false) }
        return FramingHint(people: n, text: n == 1 ? "You're in" : "All \(n) in", allIn: true)
    }
}

/// Video frame rates (0.6).
public enum FrameRateRules {
    public static let all = [24, 30, 60, 120, 240]
    /// 120 and 240 record slow motion: played back at 30, so 4× or 8× slower.
    public static func isSlowMotion(_ fps: Int) -> Bool { fps > 60 }
    public static func slowFactor(_ fps: Int) -> Int { isSlowMotion(fps) ? fps / 30 : 1 }
    public static func title(_ fps: Int) -> String {
        isSlowMotion(fps) ? "\(fps) slow-mo" : "\(fps)"
    }
    /// The one line explaining it.
    public static func explain(_ fps: Int) -> String {
        switch fps {
        case 24: "Film look."
        case 30: "Normal video."
        case 60: "Smooth movement."
        default: "Slow motion: plays \(slowFactor(fps))× slower, no sound."
        }
    }
    /// The live picture sent to the iPad never goes above 30 a second: every n-th frame is sent.
    public static func previewEvery(_ fps: Int) -> Int { max(1, fps / 30) }
    /// Of the wanted rates, the ones the lens can do; 30 is always there.
    public static func available(maxRate: Double) -> [Int] {
        all.filter { Double($0) <= maxRate + 0.5 || $0 == 30 }
    }
}

/// Background blur (0.6).
public enum BlurRules {
    public static let standard: Double = 0.5
    /// The lens opening the depth blur imitates, from the strength 0…1: f/8 (light) to f/1.4 (strong).
    public static func aperture(_ strength: Double) -> Double {
        let s = max(0, min(1, strength))
        return 8 - s * (8 - 1.4)
    }
    /// The blur radius in pixels when only a person outline is known, for a picture this wide.
    public static func radius(_ strength: Double, width: Double) -> Double {
        max(2, max(0, min(1, strength)) * width / 60)
    }
}

/// Keep or bin (0.6): the list of photos binned on the iPad or Mac, kept on the iPhone until deleted there.
public enum BinRules {
    /// Adds names, no doubles, order kept.
    public static func adding(_ names: [String], to list: [String]) -> [String] {
        var out = list
        for n in names where !out.contains(n) { out.append(n) }
        return out
    }
    /// The line on the iPhone.
    public static func line(_ count: Int) -> String {
        count == 1 ? "1 photo binned on the iPad" : "\(count) photos binned on the iPad"
    }
    /// The line on the iPad or Mac itself (0.9; before, the Mac said "on the iPad" too).
    public static func lineHere(_ count: Int) -> String {
        count == 1 ? "1 photo binned here" : "\(count) photos binned here"
    }
}
