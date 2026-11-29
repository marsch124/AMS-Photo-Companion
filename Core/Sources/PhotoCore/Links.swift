import Foundation

/// The links the Stream Deck (AMS Deck Mate) presses: amsphoto://shutter, amsphoto://zoom/in …
public enum PhotoLink {
    public static let scheme = "amsphoto"

    public enum Action: Equatable, Sendable {
        case command(Command)
        case photos
        case settings
    }

    /// What a link does, given how the camera stands now (for "next", "in", "out", "brighter" …). Nil = not a link of ours.
    public static func action(_ url: URL, state s: CameraState) -> Action? {
        guard url.scheme?.lowercased() == scheme else { return nil }
        let parts = ([url.host ?? ""] + url.pathComponents.filter { $0 != "/" }).map { $0.lowercased() }.filter { !$0.isEmpty }
        guard let first = parts.first else { return nil }
        let arg = parts.count > 1 ? parts[1] : ""
        switch first {
        case "shutter":
            // amsphoto://shutter/3 = the held Shutter key: a 3-second timer just for this shot.
            if let s = Int(arg), s > 0, ShootRules.timers.contains(s) { return .command(.timedShutter(s)) }
            return .command(.shutter)
        case "photos": return .photos
        case "settings": return .settings
        case "lock": return .command(.lock(!s.locked))
        case "brighter", "darker":
            let step: Float = first == "brighter" ? 1.0 / 3 : -1.0 / 3
            let b = min(max(s.exposureBias + step, s.biasRange.lowerBound), s.biasRange.upperBound)
            return .command(.exposureBias((b * 3).rounded() / 3))
        case "mode":
            return CaptureMode(rawValue: arg).map { .command(.mode($0)) }
        case "timer":
            if arg == "next" {
                let t = ShootRules.timers
                return .command(.timer(t[((t.firstIndex(of: s.timer) ?? 0) + 1) % t.count]))
            }
            return Int(arg).flatMap { ShootRules.timers.contains($0) ? .command(.timer($0)) : nil }
        case "zoom":
            let z: Double
            switch arg {
            case "in": z = s.zoom * 1.25
            case "out": z = s.zoom / 1.25
            default:
                guard let v = Double(arg) else { return nil }
                z = v
            }
            return .command(.setZoom(LensRules.clamp(z, min: s.minZoom, max: s.maxZoom)))
        case "aspect":
            if arg == "next" { return .command(.aspect(s.shape.next)) }
            return AspectRatio(rawValue: arg).map { .command(.aspect($0)) }
        case "flash":
            let all = FlashMode.allCases
            return .command(.flash(all[((all.firstIndex(of: s.flash) ?? 0) + 1) % all.count]))
        default:
            return nil
        }
    }
}
