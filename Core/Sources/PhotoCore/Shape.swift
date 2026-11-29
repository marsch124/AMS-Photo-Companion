import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// The picture shape. 4:3 is the camera's own full picture; the others are cut from the middle.
/// The shape follows the picture: an upright picture in 16:9 is tall (9:16).
public enum AspectRatio: String, Codable, CaseIterable, Sendable {
    case fourThree = "4:3"
    case sixteenNine = "16:9"
    case square = "1:1"

    public var title: String { rawValue }

    /// Long side ÷ short side.
    public var longOverShort: Double {
        switch self { case .fourThree: 4.0 / 3.0; case .sixteenNine: 16.0 / 9.0; case .square: 1 }
    }

    public var next: AspectRatio {
        let all = Self.allCases
        return all[(all.firstIndex(of: self)! + 1) % all.count]
    }

    /// The part of a `width` × `height` picture that is kept: centred, the long side stays along the long side.
    public func keep(width: Double, height: Double) -> CGRect {
        guard width > 0, height > 0 else { return .zero }
        let landscape = width >= height
        let long = landscape ? width : height, short = landscape ? height : width
        var keepLong = long, keepShort = short
        if long / short > longOverShort { keepLong = short * longOverShort } else { keepShort = long / longOverShort }
        let w = landscape ? keepLong : keepShort, h = landscape ? keepShort : keepLong
        return CGRect(x: ((width - w) / 2).rounded(), y: ((height - h) / 2).rounded(), width: w.rounded(), height: h.rounded())
    }

    /// Cuts a photo file (HEIC or JPEG) to this shape, keeping its details (date, place, orientation …).
    /// Returns the file unchanged for 4:3 or when it cannot be read.
    public func crop(_ data: Data) -> Data {
        guard self != .fourThree,
              let src = CGImageSourceCreateWithData(data as CFData, nil),
              let type = CGImageSourceGetType(src),
              let image = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return data }
        let rect = keep(width: Double(image.width), height: Double(image.height))
        guard rect.width < Double(image.width) || rect.height < Double(image.height),
              let cut = image.cropping(to: rect) else { return data }
        let out = NSMutableData()
        guard let dst = CGImageDestinationCreateWithData(out, type, 1, nil) else { return data }
        var props = (CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any]) ?? [:]
        props[kCGImagePropertyPixelWidth] = cut.width
        props[kCGImagePropertyPixelHeight] = cut.height
        if var exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any] {
            exif[kCGImagePropertyExifPixelXDimension] = cut.width
            exif[kCGImagePropertyExifPixelYDimension] = cut.height
            props[kCGImagePropertyExifDictionary] = exif
        }
        props[kCGImageDestinationLossyCompressionQuality] = 0.9
        CGImageDestinationAddImage(dst, cut, props as CFDictionary)
        guard CGImageDestinationFinalize(dst) else { return data }
        return out as Data
    }
}
