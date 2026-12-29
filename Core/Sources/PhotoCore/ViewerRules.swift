import Foundation

/// 0.7: what the iPad/Mac does with a photo right after it is taken.
public enum AfterPhoto: String, CaseIterable, Sendable {
    /// Stays over the live picture until Close; it can be zoomed and flicked through.
    case stay
    /// Shows for 2 seconds (as 0.5 did).
    case brief
    /// Not shown; it only goes into Photos.
    case off

    public var title: String {
        switch self {
        case .stay: "Keep it open"
        case .brief: "Show for 2 s"
        case .off: "Don't show"
        }
    }

    /// The stored choice. Before 0.7 there was only a switch "Show each photo for 2 s":
    /// off stays off, everything else becomes the new "Keep it open".
    public static func stored(raw: String?, oldSwitch: Bool?) -> AfterPhoto {
        if let raw, let a = AfterPhoto(rawValue: raw) { return a }
        return oldSwitch == false ? .off : .stay
    }
}

/// 0.7: the big photo view — zoom, move, previous and next.
public enum ViewerRules {
    /// 1 = the whole photo fits the view.
    public static let minZoom = 1.0
    public static let maxZoom = 12.0
    /// One press on + or −.
    public static let step = 1.5

    public static func clamp(_ zoom: Double) -> Double {
        guard zoom.isFinite else { return minZoom }
        return min(max(zoom, minZoom), maxZoom)
    }

    /// The size of a photo fitted into a view, keeping its shape.
    public static func fit(imageWidth: Double, imageHeight: Double, viewWidth: Double, viewHeight: Double) -> (width: Double, height: Double) {
        guard imageWidth > 0, imageHeight > 0, viewWidth > 0, viewHeight > 0 else { return (0, 0) }
        let s = min(viewWidth / imageWidth, viewHeight / imageHeight)
        return (imageWidth * s, imageHeight * s)
    }

    /// The zoom at which one dot of the photo is one dot of the screen ("real size"); never under 2×, never over the limit.
    public static func realSize(imagePixels: Double, fittedPoints: Double, screenScale: Double) -> Double {
        guard imagePixels > 0, fittedPoints > 0, screenScale > 0 else { return 2 }
        return min(max(imagePixels / (fittedPoints * screenScale), 2), maxZoom)
    }

    /// Double tap: from the whole photo to real size, from anything else back to the whole photo.
    public static func doubleTap(from zoom: Double, realSize: Double) -> Double {
        zoom > minZoom + 0.01 ? minZoom : clamp(realSize)
    }

    /// How far the photo may be moved off centre on one axis, so its edge never comes inside the view.
    public static func reach(fitted: Double, zoom: Double, view: Double) -> Double {
        max(0, (fitted * zoom - view) / 2)
    }

    /// The move, kept inside the reach.
    public static func clampOffset(_ offset: Double, fitted: Double, zoom: Double, view: Double) -> Double {
        let r = reach(fitted: fitted, zoom: zoom, view: view)
        guard offset.isFinite else { return 0 }
        return min(max(offset, -r), r)
    }

    /// The move after a zoom change: the spot in the middle of the view stays in the middle.
    public static func offset(_ offset: Double, zoomFrom old: Double, to new: Double) -> Double {
        guard old > 0 else { return 0 }
        return offset * new / old
    }

    /// The neighbour in the list (0 = newest), or nil at either end.
    public static func neighbour(of index: Int, by step: Int, count: Int) -> Int? {
        let n = index + step
        return n >= 0 && n < count ? n : nil
    }

    /// 0.9 Bin in the open photo: the photo at `index` is gone and `count` are left. The next older one now has
    /// its place and is shown; after the oldest, the one before it. nil = none left (the photo closes).
    public static func afterBin(index: Int, count: Int) -> Int? {
        guard count > 0, index >= 0 else { return nil }
        return min(index, count - 1)
    }

    /// A sideways flick counts when it is long enough and clearly more sideways than up or down.
    /// −1 = towards newer photos (flick right), +1 = towards older (flick left), 0 = no flick.
    public static func flick(dx: Double, dy: Double) -> Int {
        guard abs(dx) >= 60, abs(dx) > abs(dy) * 1.5 else { return 0 }
        return dx < 0 ? 1 : -1
    }

    /// "2.4×", or "Whole photo" at 1.
    public static func zoomText(_ zoom: Double) -> String {
        zoom <= minZoom + 0.01 ? "Whole photo" : String(format: "%.1f×", zoom)
    }
}
