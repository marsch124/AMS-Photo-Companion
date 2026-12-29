import ImageIO
import PhotoCore
import SwiftUI
#if os(macOS)
import AppKit
#endif

/// A photo read from its file, turned upright, with its size in dots.
struct LoadedPhoto {
    /// A new one for every copy read: the sharpness marks belong to exactly one copy.
    let id = UUID()
    let cg: CGImage
    let image: Image
    let width: Double
    let height: Double
    /// The long side of the file itself in dots (this copy may be smaller).
    let fileLongSide: Double

    /// The largest copy shown: a 48-megapixel photo is brought down to about 27.
    static let fullSide = 6048

    /// Read off the main thread, one photo at a time. `maxSide` caps the long side.
    static func load(_ url: URL, maxSide: Int) async -> LoadedPhoto? {
        guard let (cg, long) = await PhotoDecoder.shared.decode(url, maxSide: maxSide) else { return nil }
        return LoadedPhoto(cg: cg, image: Image(decorative: cg, scale: 1), width: Double(cg.width), height: Double(cg.height), fileLongSide: long)
    }
}

/// Decodes one photo at a time, so stepping quickly through large photos never piles up several full decodes;
/// a request that was dropped while it waited is skipped.
actor PhotoDecoder {
    static let shared = PhotoDecoder()

    func decode(_ url: URL, maxSide: Int) -> (CGImage, Double)? {
        guard !Task.isCancelled,
              let src = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxSide,
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, options as CFDictionary) else { return nil }
        let p = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any]
        let w = (p?[kCGImagePropertyPixelWidth] as? Double) ?? Double(cg.width)
        let h = (p?[kCGImagePropertyPixelHeight] as? Double) ?? Double(cg.height)
        return (cg, max(w, h, Double(max(cg.width, cg.height))))
    }
}

/// 0.9: the sharpness marks of one photo copy: the same blue points as on the live picture.
struct SharpMarks {
    let of: UUID
    let image: CGImage?
    /// How many points wide the marks are (they are drawn smoothed when the photo is shown smaller than that).
    var width: Int { image?.width ?? 0 }
    /// Hardly a mark anywhere: the photo says so in words.
    let nothing: Bool
}

/// Finds the sharp edges of a photo off the main thread, one photo at a time.
actor SharpFinder {
    static let shared = SharpFinder()
    /// Edges are looked for on a grey copy this long at most; the marks are half of it.
    static let longSide = 1920

    func find(_ cg: CGImage, colour: Color) -> (CGImage?, Bool)? {
        guard !Task.isCancelled else { return nil }
        let (w, h) = Analysis.workSize(width: cg.width, height: cg.height,
                                       longSide: min(SharpFinder.longSide, max(cg.width, cg.height)))
        guard w > 4, h > 4,
              let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                  space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        ctx.interpolationQuality = .medium
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let data = ctx.data else { return nil }
        let row = ctx.bytesPerRow
        var gray = [UInt8](repeating: 0, count: w * h)
        let bytes = data.assumingMemoryBound(to: UInt8.self)
        gray.withUnsafeMutableBufferPointer { g in
            guard let base = g.baseAddress else { return }
            for y in 0..<h { (base + y * w).update(from: bytes + y * row, count: w) }
        }
        guard !Task.isCancelled else { return nil }
        let frame = Analysis.stillSharp(gray: gray, width: w, height: h)
        let nothing = Analysis.nothingSharp(marks: Analysis.marks(in: frame.peaking), points: frame.width * frame.height)
        let image = nothing ? nil : MaskImage.make(frame.peaking, width: frame.width, height: frame.height, stripes: false, colour: colour)
        return (image, nothing)
    }
}

/// 0.7: one photo, big. Zoom with two fingers, the + and − buttons, a double tap, or the scroll wheel on the Mac;
/// drag to move it; the arrows, the arrow keys or a sideways flick go to the photo before or after.
/// Zoom and position are kept from photo to photo, so the same spot can be compared across shots.
struct PhotoViewer: View {
    let model: RemoteModel
    let photo: RemoteModel.Received
    /// Goes up when a brand-new photo arrives: back to the whole photo.
    var fresh = 0
    /// False while a page lies over this photo: its arrow keys then belong to that page (0.9).
    var keys = true
    /// Asked to show a neighbour (the one before or after in Photos).
    var show: (RemoteModel.Received) -> Void

    @State private var loaded: LoadedPhoto?
    @State private var failed = false
    @State private var zoom = ViewerRules.minZoom
    @State private var offset = CGSize.zero
    @State private var pinchFrom: Double?
    @State private var dragFrom: CGSize?
    /// True only while the fingers are down; a gesture the system breaks off (an alert, a rotation) ends it too.
    @GestureState private var pinching = false
    @GestureState private var dragging = false
    @State private var lastPinch = Date.distantPast
    /// A drag that a pinch joined: it neither moves the photo nor counts as a flick, until all fingers are up.
    @State private var dragSpoiled = false
    @Environment(\.displayScale) private var displayScale
    /// 0.9: sharpness marks on the photo; stays as set from photo to photo.
    @AppStorage("viewerSharp") private var sharpOn = false
    @State private var marks: SharpMarks?
    @State private var marksBusy = false

    private var index: Int? { model.photos.firstIndex { $0.id == photo.id } }

    var body: some View {
        GeometryReader { geo in
            let fit = fitted(in: geo.size)
            ZStack {
                Color.black
                if let loaded {
                    loaded.image
                        .resizable()
                        .interpolation(.high)
                        .frame(width: fit.width * zoom, height: fit.height * zoom)
                        // Kept inside the view at every draw: also after a resize, a rotation or a photo of another shape.
                        .offset(clamped(offset, fit: fit, view: geo.size))
                    if sharpOn, let marks, marks.of == loaded.id, let img = marks.image {
                        Image(decorative: img, scale: 1)
                            .resizable()
                            // Shown smaller than the marks were found: smoothed, so thin lines do not drop out.
                            .interpolation(fit.width * zoom * displayScale < Double(marks.width) ? .medium : .none)
                            .frame(width: fit.width * zoom, height: fit.height * zoom)
                            .offset(clamped(offset, fit: fit, view: geo.size))
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                } else if failed {
                    Label("This photo cannot be shown here. It is in the iPhone's Photos.", systemImage: "photo")
                        .foregroundStyle(.white).padding(24)
                } else {
                    ProgressView().tint(.white)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
            .contentShape(Rectangle())
            .onTapGesture(count: 2) { doubleTap(fit: fit, view: geo.size) }
            .gesture(drag(fit: fit, view: geo.size))
            .simultaneousGesture(pinch(fit: fit, view: geo.size))
            #if os(macOS)
            .background(ScrollCatcher { dy, precise in
                setZoom(zoom * exp(dy * (precise ? 0.01 : 0.12)), fit: fit, view: geo.size)
            })
            #endif
            // In a narrow view (Pro open on an upright iPad) the pill moves left, clear of Bin and Close.
            .overlay(alignment: geo.size.width < 460 ? .topLeading : .top) { counter.padding(.leading, geo.size.width < 460 ? 8 : 0) }
            .overlay(alignment: .leading) { arrow(-1) }
            .overlay(alignment: .trailing) { arrow(1) }
            .overlay(alignment: .bottom) { zoomBar(fit: fit, view: geo.size) }
        }
        .task(id: photo.id) { await load() }
        .task(id: marksKey) { await findMarks() }
        .onChange(of: fresh) { zoom = ViewerRules.minZoom; offset = .zero }
        .onChange(of: pinching) { _, on in if !on { pinchFrom = nil; lastPinch = Date() } }
        .onChange(of: dragging) { _, on in if !on { dragFrom = nil; dragSpoiled = false } }
    }

    // MARK: reading the file

    private func load() async {
        failed = false
        // First a quick small copy (also all a burst needs while its photos rush past), then the full one.
        // The photo before stays on show until then, so nothing flashes black.
        let small = await LoadedPhoto.load(photo.url, maxSide: 1600)
        guard !Task.isCancelled else { return }
        guard let small else {
            // This file cannot be read (not written, or binned): never leave the photo before under its name.
            loaded = nil
            failed = true
            return
        }
        loaded = small
        try? await Task.sleep(for: .milliseconds(300))
        guard !Task.isCancelled else { return }
        let full = await LoadedPhoto.load(photo.url, maxSide: LoadedPhoto.fullSide)
        guard !Task.isCancelled, let full else { return }
        loaded = full
    }

    // MARK: sharpness marks (0.9)

    private var markColour: Color { model.helpers.peakColour.colour }

    /// Found again for each copy read (the quick small one, then the full one), and when the colour changes.
    private var marksKey: String {
        guard sharpOn, let loaded else { return "off" }
        return "\(loaded.id)-\(model.helpers.peakColour)"
    }

    private func findMarks() async {
        guard sharpOn, let loaded else { marks = nil; marksBusy = false; return }
        marksBusy = true
        let found = await SharpFinder.shared.find(loaded.cg, colour: markColour)
        guard !Task.isCancelled else { return }
        marks = SharpMarks(of: loaded.id, image: found?.0, nothing: found?.1 ?? false)
        marksBusy = false
    }

    // MARK: sizes

    private func fitted(in view: CGSize) -> CGSize {
        guard let loaded else { return .zero }
        let f = ViewerRules.fit(imageWidth: loaded.width, imageHeight: loaded.height, viewWidth: view.width, viewHeight: view.height)
        return CGSize(width: f.width, height: f.height)
    }

    private func clamped(_ o: CGSize, fit: CGSize, view: CGSize, zoom z: Double? = nil) -> CGSize {
        let z = z ?? zoom
        return CGSize(width: ViewerRules.clampOffset(o.width, fitted: fit.width, zoom: z, view: view.width),
                      height: ViewerRules.clampOffset(o.height, fitted: fit.height, zoom: z, view: view.height))
    }

    private func setZoom(_ new: Double, fit: CGSize, view: CGSize) {
        let z = ViewerRules.clamp(new)
        // From where the photo is drawn now (the stored move may be further out after a resize or another shape).
        let from = clamped(offset, fit: fit, view: view)
        let moved = CGSize(width: ViewerRules.offset(from.width, zoomFrom: zoom, to: z),
                           height: ViewerRules.offset(from.height, zoomFrom: zoom, to: z))
        offset = clamped(moved, fit: fit, view: view, zoom: z)
        zoom = z
    }

    private func doubleTap(fit: CGSize, view: CGSize) {
        guard let loaded, fit.width > 0 else { return }
        // Real size goes by the full copy, also while only the quick small one is on show.
        let long = max(loaded.width, loaded.height)
        let fullWidth = loaded.width * min(loaded.fileLongSide, Double(LoadedPhoto.fullSide)) / max(long, 1)
        let real = ViewerRules.realSize(imagePixels: max(fullWidth, loaded.width), fittedPoints: fit.width, screenScale: displayScale)
        withAnimation(.snappy(duration: 0.2)) { setZoom(ViewerRules.doubleTap(from: zoom, realSize: real), fit: fit, view: view) }
    }

    // MARK: fingers and mouse

    private func pinch(fit: CGSize, view: CGSize) -> some Gesture {
        MagnifyGesture()
            .updating($pinching) { _, on, _ in on = true }
            .onChanged { v in
                if pinchFrom == nil { pinchFrom = zoom; dragFrom = nil; if dragging { dragSpoiled = true } }
                setZoom((pinchFrom ?? 1) * v.magnification, fit: fit, view: view)
            }
            .onEnded { _ in pinchFrom = nil; lastPinch = Date() }
    }

    private func drag(fit: CGSize, view: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 8)
            .updating($dragging) { _, on, _ in on = true }
            .onChanged { v in
                // Two fingers zoom; they do not also move the photo.
                if pinchFrom != nil { dragSpoiled = true }
                guard !dragSpoiled, zoom > ViewerRules.minZoom + 0.01 else { return }
                if dragFrom == nil { dragFrom = clamped(offset, fit: fit, view: view) }
                let from = dragFrom ?? .zero
                offset = clamped(CGSize(width: from.width + v.translation.width, height: from.height + v.translation.height), fit: fit, view: view)
            }
            .onEnded { v in
                let spoiled = dragSpoiled
                defer { dragFrom = nil; dragSpoiled = false }
                // The whole photo is showing: a sideways flick goes to its neighbour (never the end of a pinch).
                guard !spoiled, pinchFrom == nil, Date().timeIntervalSince(lastPinch) > 0.4, zoom <= ViewerRules.minZoom + 0.01 else { return }
                let step = ViewerRules.flick(dx: v.translation.width, dy: v.translation.height)
                if step != 0 { go(step) }
            }
    }

    private func go(_ step: Int) {
        guard let i = index, let n = ViewerRules.neighbour(of: i, by: step, count: model.photos.count) else { return }
        show(model.photos[n])
    }

    // MARK: the marks on top

    @ViewBuilder private var counter: some View {
        VStack(spacing: 6) {
            if let i = index, model.photos.count > 1 {
                Pill(text: "\(i + 1) of \(model.photos.count)")
                    .accessibilityIdentifier("viewerCount")
            }
        }
        .padding(.top, 8)
    }

    @ViewBuilder private func arrow(_ step: Int) -> some View {
        if let i = index, ViewerRules.neighbour(of: i, by: step, count: model.photos.count) != nil {
            Button { go(step) } label: {
                Image(systemName: step < 0 ? "chevron.left" : "chevron.right")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(.black.opacity(0.55), in: Circle())
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .keyboardShortcut(keys ? KeyboardShortcut(step < 0 ? .leftArrow : .rightArrow, modifiers: []) : nil)
            .padding(.horizontal, 8)
            .accessibilityLabel(step < 0 ? "Newer photo" : "Older photo")
            .accessibilityIdentifier(step < 0 ? "viewerNewer" : "viewerOlder")
        }
    }

    private func zoomBar(fit: CGSize, view: CGSize) -> some View {
        VStack(spacing: 6) {
            // Above the Sharpness button it belongs to (at the top it could meet Bin and Close in a narrow view).
            if sharpOn, let marks, marks.of == loaded?.id, marks.nothing {
                Pill(text: "Nothing sharp found", symbol: "triangle.lefthalf.filled", tint: markColour)
                    .accessibilityIdentifier("viewerNothingSharp")
            }
            zoomButtons(fit: fit, view: view)
        }
        .padding(.bottom, 8)
        .opacity(loaded == nil ? 0 : 1)
    }

    private func zoomButtons(fit: CGSize, view: CGSize) -> some View {
        HStack(spacing: 2) {
            zoomButton("minus.magnifyingglass", "Zoom out", "viewerZoomOut", off: zoom <= ViewerRules.minZoom + 0.01) {
                setZoom(zoom / ViewerRules.step, fit: fit, view: view)
            }
            Text(ViewerRules.zoomText(zoom))
                .font(.footnote.weight(.semibold))
                .monospacedDigit()
                .frame(minWidth: 86)
                .accessibilityIdentifier("viewerZoomText")
            zoomButton("plus.magnifyingglass", "Zoom in", "viewerZoomIn", off: zoom >= ViewerRules.maxZoom - 0.01) {
                setZoom(zoom * ViewerRules.step, fit: fit, view: view)
            }
            Rectangle().fill(.white.opacity(0.3)).frame(width: 1, height: 18).padding(.horizontal, 4)
            sharpButton
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 4)
        .background(.black.opacity(0.6), in: Capsule())
    }

    /// 0.9: shows in the marks' colour what is sharp in this photo.
    private var sharpButton: some View {
        Button { sharpOn.toggle() } label: {
            HStack(spacing: 5) {
                ZStack {
                    Image(systemName: "triangle.lefthalf.filled").opacity(marksBusy ? 0 : 1)
                    if marksBusy { ProgressView().controlSize(.small).tint(.white) }
                }
                Text("Sharpness")
            }
            .font(.footnote.weight(.semibold))
            .lineLimit(1)
            .foregroundStyle(sharpOn ? markColour : .white)
            .padding(.horizontal, 9).frame(height: 24)
            .background(sharpOn ? Color.white.opacity(0.2) : .clear, in: Capsule())
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.trailing, 3)
        .accessibilityLabel("Sharpness marks")
        .accessibilityValue(sharpOn ? "On" : "Off")
        .accessibilityIdentifier("viewerSharp")
    }

    private func zoomButton(_ symbol: String, _ label: String, _ id: String, off: Bool, action: @escaping () -> Void) -> some View {
        Button { withAnimation(.snappy(duration: 0.15)) { action() } } label: {
            Image(systemName: symbol).font(.title3).frame(width: 36, height: 30).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(off)
        .opacity(off ? 0.4 : 1)
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }
}

#if os(macOS)
/// The Mac's scroll wheel (or two fingers on the trackpad) over the photo zooms it.
private struct ScrollCatcher: NSViewRepresentable {
    let onScroll: (_ dy: Double, _ precise: Bool) -> Void

    func makeNSView(context: Context) -> NSView {
        let v = NSView()
        context.coordinator.view = v
        context.coordinator.start()
        return v
    }

    func updateNSView(_ nsView: NSView, context: Context) { context.coordinator.onScroll = onScroll }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) { coordinator.stop() }

    func makeCoordinator() -> Coordinator { Coordinator(onScroll: onScroll) }

    final class Coordinator {
        var onScroll: (Double, Bool) -> Void
        weak var view: NSView?
        private var monitor: Any?

        init(onScroll: @escaping (Double, Bool) -> Void) { self.onScroll = onScroll }

        func start() {
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                guard let self, let view = self.view, let window = view.window, event.window === window,
                      window.attachedSheet == nil,
                      view.bounds.contains(view.convert(event.locationInWindow, from: nil)),
                      event.scrollingDeltaY != 0 else { return event }
                self.onScroll(event.scrollingDeltaY, event.hasPreciseScrollingDeltas)
                return nil
            }
        }

        func stop() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }
    }
}
#endif
