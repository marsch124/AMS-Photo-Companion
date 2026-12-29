import Foundation

/// The picture checks, worked out on the iPhone from a small grey copy of the live picture (320 × 240 or so)
/// and sent a few times a second: the brightness graph, the too-bright stripes and the sharpness marks.
public struct OverlayFrame: Equatable, Sendable {
    public static let bins = 64
    public var width: Int
    public var height: Int
    /// 64 bars, dark to bright, each 0…255 (the tallest is 255). Empty when not asked for.
    public var histogram: [UInt8]
    /// One bit per point: too bright (burnt white). Empty when not asked for.
    public var zebra: [UInt8]
    /// One bit per point: a sharp edge. Empty when not asked for.
    public var peaking: [UInt8]

    public init(width: Int, height: Int, histogram: [UInt8] = [], zebra: [UInt8] = [], peaking: [UInt8] = []) {
        self.width = width; self.height = height
        self.histogram = histogram; self.zebra = zebra; self.peaking = peaking
    }

    public var maskBytes: Int { (width * height + 7) / 8 }

    public static func bit(_ mask: [UInt8], _ i: Int) -> Bool {
        let byte = i >> 3
        return byte < mask.count && mask[byte] & (1 << UInt8(i & 7)) != 0
    }

    /// Layout: width (2), height (2), flags (1: 1 histogram, 2 zebra, 4 peaking), then the parts in that order.
    public func encoded() -> Data {
        var out = Data(UInt16(width).bigEndianBytes + UInt16(height).bigEndianBytes)
        let flags: UInt8 = (histogram.isEmpty ? 0 : 1) | (zebra.isEmpty ? 0 : 2) | (peaking.isEmpty ? 0 : 4)
        out.append(flags)
        if !histogram.isEmpty { out.append(contentsOf: histogram) }
        if !zebra.isEmpty { out.append(contentsOf: zebra) }
        if !peaking.isEmpty { out.append(contentsOf: peaking) }
        return out
    }

    public static func decode(_ payload: Data) -> OverlayFrame? {
        let b = [UInt8](payload)
        guard b.count >= 5 else { return nil }
        let w = Int(b[0]) << 8 | Int(b[1]), h = Int(b[2]) << 8 | Int(b[3]), flags = b[4]
        guard w > 0, h > 0, w * h <= 4_000_000 else { return nil }
        var f = OverlayFrame(width: w, height: h)
        var i = 5
        func take(_ n: Int) -> [UInt8]? {
            guard i + n <= b.count else { return nil }
            defer { i += n }
            return Array(b[i..<i + n])
        }
        if flags & 1 != 0 { guard let h = take(bins) else { return nil }; f.histogram = h }
        if flags & 2 != 0 { guard let z = take(f.maskBytes) else { return nil }; f.zebra = z }
        if flags & 4 != 0 { guard let p = take(f.maskBytes) else { return nil }; f.peaking = p }
        return f
    }
}

public enum Analysis {
    /// Brighter than this (0…255) counts as burnt white.
    public static let zebraLevel: UInt8 = 245
    /// A brightness jump bigger than this between neighbours counts as a sharp edge.
    public static let edgeLevel = 48

    /// Makes a small grey copy from the brightness plane of a camera frame (nearest point, fast).
    public static func downsample(luma: UnsafePointer<UInt8>, width: Int, height: Int, bytesPerRow: Int,
                                  toWidth ow: Int, toHeight oh: Int) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: ow * oh)
        for y in 0..<oh {
            let sy = min(height - 1, y * height / oh)
            let row = luma + sy * bytesPerRow
            for x in 0..<ow {
                out[y * ow + x] = row[min(width - 1, x * width / ow)]
            }
        }
        return out
    }

    /// The small size to work on for a picture of `width` × `height`: 320 points on the long side.
    public static func workSize(width: Int, height: Int, longSide: Int = 320) -> (Int, Int) {
        guard width > 0, height > 0 else { return (longSide, longSide) }
        if width >= height { return (longSide, max(1, longSide * height / width)) }
        return (max(1, longSide * width / height), longSide)
    }

    public static func compute(gray: [UInt8], width w: Int, height h: Int, set: OverlaySet) -> OverlayFrame {
        var frame = OverlayFrame(width: w, height: h)
        guard gray.count >= w * h, w > 2, h > 2 else { return frame }
        if set.histogram { frame.histogram = histogram(gray) }
        if set.zebra {
            var mask = [UInt8](repeating: 0, count: frame.maskBytes)
            for i in 0..<(w * h) where gray[i] >= zebraLevel { mask[i >> 3] |= 1 << UInt8(i & 7) }
            frame.zebra = mask
        }
        if set.peaking {
            var mask = [UInt8](repeating: 0, count: frame.maskBytes)
            for y in 1..<(h - 1) {
                for x in 1..<(w - 1) {
                    let i = y * w + x
                    let dx = abs(Int(gray[i + 1]) - Int(gray[i - 1]))
                    let dy = abs(Int(gray[i + w]) - Int(gray[i - w]))
                    if dx + dy > edgeLevel * 2 { mask[i >> 3] |= 1 << UInt8(i & 7) }
                }
            }
            frame.peaking = mask
        }
        return frame
    }

    /// 0.9 Sharpness marks on a finished photo. Edges are looked for on a grey copy twice as fine as the marks
    /// that are drawn, so a slightly soft photo gets few marks; a mark is set where any of its four fine points
    /// is an edge. The result is half as wide and half as high as the grey copy.
    public static func stillSharp(gray: [UInt8], width w: Int, height h: Int) -> OverlayFrame {
        let ow = w / 2, oh = h / 2
        var frame = OverlayFrame(width: ow, height: oh)
        guard gray.count >= w * h, ow > 1, oh > 1 else { return frame }
        var mask = [UInt8](repeating: 0, count: frame.maskBytes)
        gray.withUnsafeBufferPointer { g in
            for y in 1..<(h - 1) {
                let oy = y / 2
                guard oy < oh else { continue }
                for x in 1..<(w - 1) {
                    let i = y * w + x
                    let dx = abs(Int(g[i + 1]) - Int(g[i - 1]))
                    let dy = abs(Int(g[i + w]) - Int(g[i - w]))
                    guard dx + dy > edgeLevel * 2 else { continue }
                    let ox = x / 2
                    guard ox < ow else { continue }
                    let o = oy * ow + ox
                    mask[o >> 3] |= 1 << UInt8(o & 7)
                }
            }
        }
        frame.peaking = mask
        return frame
    }

    /// How many points of a mask are set.
    public static func marks(in mask: [UInt8]) -> Int { mask.reduce(0) { $0 + $1.nonzeroBitCount } }

    /// Too few marks to call anything sharp: fewer than 1 point in 5 000.
    public static func nothingSharp(marks: Int, points: Int) -> Bool { points <= 0 || marks * 5000 < points }

    /// 64 bars; the tallest is 255, the others in proportion.
    public static func histogram(_ gray: [UInt8]) -> [UInt8] {
        var counts = [Int](repeating: 0, count: OverlayFrame.bins)
        for v in gray { counts[Int(v) * OverlayFrame.bins / 256] += 1 }
        let top = max(counts.max() ?? 1, 1)
        return counts.map { UInt8(min(255, $0 * 255 / top)) }
    }

    /// Share of the picture that is burnt white (0…1).
    public static func burntShare(_ frame: OverlayFrame) -> Double {
        guard !frame.zebra.isEmpty else { return 0 }
        let on = frame.zebra.reduce(0) { $0 + $1.nonzeroBitCount }
        return Double(on) / Double(max(frame.width * frame.height, 1))
    }
}
