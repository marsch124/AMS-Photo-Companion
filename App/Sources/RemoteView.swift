import PhotoCore
import SwiftUI

/// The iPad/Mac screen: the live picture on the left, the controls in a column on the right.
struct RemoteView: View {
    @Bindable var model: RemoteModel
    @State private var showPro = false

    var body: some View {
        Group {
            if model.connected {
                live
            } else {
                LookingView(model: model, showSettings: $model.showSettings)
            }
        }
        .sheet(isPresented: $model.showSettings) { SettingsView(remote: model) }
        .sheet(isPresented: $model.showPhotos) { PhotosPage(model: model) }
        .onAppear {
            guard model.demo else { return }
            let args = ProcessInfo.processInfo.arguments
            showPro = args.contains("-demoPro")
            model.showPhotos = args.contains("-demoPhotos") || args.contains("-demoSort")
            model.showSettings = args.contains("-demoSettings")
        }
    }

    private var live: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                LivePicture(model: model, proOpen: showPro)
                Strip06(model: model)
                BottomBar(model: model)
            }
            .overlay(alignment: .trailing) {
                if showPro {
                    ProPanel(model: model, shown: $showPro)
                        .transition(.move(edge: .trailing))
                }
            }
            SideColumn(model: model, showPro: $showPro, showPhotos: $model.showPhotos, showSettings: $model.showSettings)
        }
        .background(Color.black)
        .animation(.snappy(duration: 0.25), value: showPro)
        .preferredColorScheme(.dark)
    }
}

// MARK: the live picture with its helpers

struct LivePicture: View {
    @Bindable var model: RemoteModel
    var proOpen = false
    @State private var focusAt: CGPoint?
    @State private var zoomStart: Double?

    var body: some View {
        GeometryReader { geo in
            let rect = fitted(model.videoSize, in: geo.size)
            ZStack(alignment: .topLeading) {
                Color.black
                Group {
                    if model.demo { DemoScene() } else { StreamView(display: model.display) }
                }
                .frame(width: rect.width, height: rect.height)
                .offset(x: rect.minX, y: rect.minY)
                .accessibilityIdentifier("livePicture")

                ShapeBands(shape: model.state.mode == .video ? .sixteenNine : model.state.shape, size: rect.size)
                    .frame(width: rect.width, height: rect.height)
                    .offset(x: rect.minX, y: rect.minY)
                    .allowsHitTesting(false)

                HelperLayer(model: model)
                    .frame(width: rect.width, height: rect.height)
                    .offset(x: rect.minX, y: rect.minY)
                    .allowsHitTesting(false)

                Overlay06(model: model, size: rect.size)
                    .offset(x: rect.minX, y: rect.minY)
                    .allowsHitTesting(false)

                if model.drawingMotion {
                    DrawLayer(model: model, size: rect.size)
                        .offset(x: rect.minX, y: rect.minY)
                }

                ShutterBlink(count: model.blinks)
                    .frame(width: rect.width, height: rect.height)
                    .offset(x: rect.minX, y: rect.minY)
                    .allowsHitTesting(false)

                if let p = focusAt {
                    RoundedRectangle(cornerRadius: 3).stroke(Theme.lens, lineWidth: 1.5)
                        .frame(width: 70, height: 70)
                        .position(p)
                        .allowsHitTesting(false)
                }
                statusPills.padding(10)
            }
            .contentShape(Rectangle())
            .onTapGesture { p in tap(p, in: rect) }
            .onLongPressGesture(minimumDuration: 0.6) { model.send(.lock(!model.state.locked)) }
            .gesture(MagnifyGesture()
                .onChanged { v in
                    if zoomStart == nil { zoomStart = model.state.zoom }
                    let z = LensRules.clamp((zoomStart ?? 1) * v.magnification, min: model.state.minZoom, max: model.state.maxZoom)
                    model.state.zoom = z
                    model.send(.setZoom(z))
                }
                .onEnded { _ in zoomStart = nil })
            .overlay { middle }
            .overlay { ShownPhotoView(model: model, proOpen: proOpen) }
            .overlay(alignment: .bottom) {
                // Above the open photo's zoom bar, not on it (0.9).
                if let n = model.note {
                    Pill(text: n).padding(.bottom, model.shownStays && model.shownPhoto != nil ? 84 : 12).transition(.opacity)
                }
            }
        }
        .clipped()
    }

    private func tap(_ p: CGPoint, in rect: CGRect) {
        guard rect.contains(p) else { return }
        if model.pickingWhite {
            model.pickingWhite = false
            model.send(.whiteAt(x: (p.x - rect.minX) / rect.width, y: (p.y - rect.minY) / rect.height))
            return
        }
        if model.following {
            model.following = false
            model.send(.track(x: (p.x - rect.minX) / rect.width, y: (p.y - rect.minY) / rect.height))
            return
        }
        focusAt = p
        model.send(.focus(x: (p.x - rect.minX) / rect.width, y: (p.y - rect.minY) / rect.height))
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { if focusAt == p { focusAt = nil } }
    }

    private var statusPills: some View {
        let s = model.state
        return HStack(spacing: 6) {
            if let b = s.battery {
                Pill(text: b < 20 && !s.charging ? "Battery low" : "iPhone \(b)%",
                     symbol: s.charging ? "battery.100percent.bolt" : b < 20 ? "battery.25percent" : "battery.75percent")
                    .accessibilityIdentifier("batteryPill")
            }
            if s.heat != .normal { Pill(text: s.heat.title, symbol: "thermometer.medium") }
            if s.waitingForStill == true { Pill(text: "Hold still…", symbol: "hand.raised.slash").accessibilityIdentifier("holdStillPill") }
            if let f = s.framing {
                Pill(text: f.text, symbol: f.allIn ? "checkmark.circle" : "person.2", tint: f.allIn ? Theme.level : .white)
                    .accessibilityIdentifier("framingPill")
            }
            if s.locked { Pill(text: "Locked", symbol: "lock.fill", tint: Theme.lens) }
            if let series = s.series { Pill(text: series.text, symbol: series.kind.symbol).accessibilityIdentifier("seriesPill") }
            if model.pickingWhite {
                Pill(text: "Tap something white", symbol: "eyedropper").accessibilityIdentifier("pickWhiteHint")
            }
            if s.recording { Pill(text: "Recording \(ShootRules.clock(s.recordingSeconds))", symbol: "record.circle", tint: Theme.record) }
            if s.timelapse.running {
                Pill(text: "Time-lapse · \(s.timelapse.taken) taken" + (s.timelapse.nextIn.map { " · next in \($0) s" } ?? ""),
                     symbol: "timelapse", tint: Theme.timer)
            }
        }
    }

    @ViewBuilder private var middle: some View {
        if let c = model.state.countdown {
            Text("\(c)")
                .font(.system(size: 120, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.timer)
                .shadow(radius: 8)
                .allowsHitTesting(false)
                .accessibilityIdentifier("countdown")
        }
    }
}

/// Fits a picture of `size` into `box`, centred.
func fitted(_ size: CGSize, in box: CGSize) -> CGRect {
    guard size.width > 0, size.height > 0, box.width > 0, box.height > 0 else { return CGRect(origin: .zero, size: box) }
    let s = min(box.width / size.width, box.height / size.height)
    let w = size.width * s, h = size.height * s
    return CGRect(x: (box.width - w) / 2, y: (box.height - h) / 2, width: w, height: h)
}

struct HelperLayer: View {
    let model: RemoteModel

    var body: some View {
        let h = model.helpers
        ZStack {
            if let o = model.overlay {
                if h.zebra, let img = MaskImage.make(o.zebra, width: o.width, height: o.height, stripes: true, colour: Theme.bright) {
                    Image(decorative: img, scale: 1).resizable().interpolation(.none)
                }
                if h.peaking, let img = MaskImage.make(o.peaking, width: o.width, height: o.height, stripes: false, colour: h.peakColour.colour) {
                    Image(decorative: img, scale: 1).resizable().interpolation(.none)
                }
            }
            if h.grid { GridLines(kind: h.gridKind) }
            if h.level, let t = model.state.tilt { LevelLine(tilt: t) }
            if h.histogram, let bars = model.overlay?.histogram, !bars.isEmpty {
                HistogramView(bars: bars)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .padding(10)
            }
        }
    }
}

struct GridLines: View {
    var kind: GridKind = .thirds
    var body: some View {
        Canvas { ctx, size in
            var p = Path()
            if kind == .cross {
                // One centre cross: short arms (about 6 % long each) and a small circle.
                let cx = size.width / 2, cy = size.height / 2
                let arm = min(size.width, size.height) * 0.06
                p.move(to: CGPoint(x: cx - arm, y: cy)); p.addLine(to: CGPoint(x: cx + arm, y: cy))
                p.move(to: CGPoint(x: cx, y: cy - arm)); p.addLine(to: CGPoint(x: cx, y: cy + arm))
                p.addEllipse(in: CGRect(x: cx - arm / 3, y: cy - arm / 3, width: arm * 2 / 3, height: arm * 2 / 3))
            } else {
                for f in GridKind.lines(kind) {
                    let x = size.width * CGFloat(f), y = size.height * CGFloat(f)
                    p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: size.height))
                    p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: size.width, y: y))
                }
            }
            ctx.stroke(p, with: .color(.white.opacity(0.45)), lineWidth: 0.7)
        }
        .accessibilityIdentifier("gridLines")
    }
}

extension MarkColour {
    var colour: Color {
        switch self {
        case .blue: Theme.sharp
        case .white: .white
        case .red: .red
        case .yellow: .yellow
        }
    }
}

struct LevelLine: View {
    let tilt: Double
    var body: some View {
        let straight = LevelRules.isLevel(tilt)
        let colour: Color = straight ? Theme.level : .white
        VStack(spacing: 6) {
            Capsule().fill(colour).frame(width: 160, height: straight ? 3 : 2)
                .rotationEffect(.degrees(-tilt))
            Text(straight ? "Straight" : String(format: "%.1f°", abs(tilt)))
                .font(.caption.weight(.semibold)).foregroundStyle(colour)
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(.black.opacity(0.45), in: Capsule())
        }
        .accessibilityIdentifier("levelLine")
    }
}

struct HistogramView: View {
    let bars: [UInt8]
    var body: some View {
        Canvas { ctx, size in
            let w = size.width / CGFloat(bars.count)
            var p = Path()
            for (i, b) in bars.enumerated() {
                let h = size.height * CGFloat(b) / 255
                p.addRect(CGRect(x: CGFloat(i) * w, y: size.height - h, width: max(w - 0.5, 0.5), height: h))
            }
            ctx.fill(p, with: .color(.white.opacity(0.85)))
        }
        .frame(width: 128, height: 52)
        .padding(5)
        .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 6))
        .accessibilityIdentifier("histogram")
    }
}

/// Turns a 1-bit mask into a coloured picture (stripes for too bright, solid points for sharp).
enum MaskImage {
    static func make(_ mask: [UInt8], width w: Int, height h: Int, stripes: Bool, colour: Color) -> CGImage? {
        guard !mask.isEmpty, w > 0, h > 0 else { return nil }
        #if os(iOS)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(colour).getRed(&r, green: &g, blue: &b, alpha: &a)
        #else
        let c = NSColor(colour).usingColorSpace(.sRGB) ?? .systemPink
        let r = c.redComponent, g = c.greenComponent, b = c.blueComponent
        #endif
        var px = [UInt8](repeating: 0, count: w * h * 4)
        for i in 0..<(w * h) where OverlayFrame.bit(mask, i) {
            if stripes && ((i % w) + (i / w)) % 4 >= 2 { continue }
            px[i * 4] = UInt8(r * 255); px[i * 4 + 1] = UInt8(g * 255); px[i * 4 + 2] = UInt8(b * 255); px[i * 4 + 3] = 255
        }
        guard let provider = CGDataProvider(data: Data(px) as CFData) else { return nil }
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                       space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}

// MARK: under the picture: lenses, zoom, brighter/darker

struct BottomBar: View {
    @Bindable var model: RemoteModel

    var body: some View {
        let s = model.state
        HStack(spacing: 14) {
            HStack(spacing: 6) {
                let chosen = LensRules.selected(zoom: s.zoom, in: s.lenses)
                ForEach(s.lenses, id: \.self) { lens in
                    let on = lens == chosen
                    Button { model.send(.setZoom(lens.factor)) } label: {
                        Text(LensRules.label(on ? s.zoom : lens.factor, selected: on))
                            .font(.footnote.weight(.semibold).monospacedDigit())
                            .foregroundStyle(on ? .black : .white)
                            .frame(width: 38, height: 38)
                            .background(on ? Color.white : Color.white.opacity(0.14), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("lens-\(lens.label)")
                }
            }
            HStack(spacing: 6) {
                Image(systemName: "plus.magnifyingglass")
                Slider(value: Binding(get: { log(s.zoom) }, set: { v in
                    let z = exp(v); model.state.zoom = z; model.send(.setZoom(z))
                }), in: log(s.minZoom)...log(max(s.maxZoom, s.minZoom + 0.1)))
                .tint(.white)
                .accessibilityIdentifier("zoomSlider")
            }
            .frame(maxWidth: 220)
            HStack(spacing: 6) {
                Image(systemName: "sun.max")
                Slider(value: Binding(get: { Double(s.exposureBias) }, set: { v in
                    let b = Float((v * 3).rounded() / 3); model.state.exposureBias = b; model.send(.exposureBias(b))
                }), in: Double(s.biasRange.lowerBound)...Double(s.biasRange.upperBound))
                .tint(.white)
                Text(ProRules.biasText(s.exposureBias)).font(.footnote.monospacedDigit()).frame(width: 34)
            }
            .frame(maxWidth: 260)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Brighter / darker")
            .accessibilityIdentifier("brightnessSlider")
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 12).padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(Color(white: 0.07))
    }
}

// MARK: the right column

struct SideColumn: View {
    @Bindable var model: RemoteModel
    @Binding var showPro: Bool
    @Binding var showPhotos: Bool
    @Binding var showSettings: Bool
    /// 0.8: two columns of buttons under three headings (one narrow column of 86 before).
    static let cell: CGFloat = 84
    static let width: CGFloat = 184

    private var s: CameraState { model.state }
    private let two = [GridItem(.fixed(SideColumn.cell), spacing: 4), GridItem(.fixed(SideColumn.cell), spacing: 4)]

    var body: some View {
        GeometryReader { geo in
        ScrollView(.vertical, showsIndicators: false) {
        VStack(spacing: 0) {
            // What the picture will be.
            group("Shot", Theme.groupShot) {
                kind
                shape
                burst
                live
                blur
                frameRate
                interval
                flash
            }
            // What the iPhone does without a finger on the shutter.
            group("By itself", Theme.groupSelf) {
                timer
                handsFree
                movement
                follow
            }
            group("Tools", Theme.groupTools) {
                HelpersMenu(model: model)
                SetupsMenu(model: model)
                pro
                ColumnButton(symbol: "gearshape", word: "Settings") { showSettings = true }
                    .accessibilityIdentifier("settingsButton")
            }
            Spacer(minLength: 10)
            // As on the iPhone's camera: the last photo sits beside the shutter.
            HStack(alignment: .top, spacing: 0) {
                // 14 down: the small picture's middle is level with the middle of the shutter ring.
                photos.padding(.leading, 10).padding(.top, 14)
                ShutterButton(state: s) { model.send(.shutter) } hold: { model.send(.timedShutter(ShootRules.holdTimer)) }
                    .frame(maxWidth: .infinity)
                    // 0.9: the space bar is the shutter (the ring itself is not a button a key can press).
                    .background {
                        Button("Take photo") { model.spaceShutter() }
                            .keyboardShortcut(.space, modifiers: [])
                            .opacity(0).allowsHitTesting(false).accessibilityHidden(true)
                    }
            }
            ModeSwitch(mode: s.mode, locked: s.recording || s.timelapse.running) { model.send(.mode($0)) }
                .padding(.top, 6)
        }
        .foregroundStyle(.white)
        .padding(.top, 8).padding(.bottom, 10)
        .frame(width: SideColumn.width)
        .frame(minHeight: geo.size.height)
        // The words stay near their standard size, so the two columns never spill at very large text settings.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        }
        }
        .frame(width: SideColumn.width)
        .background(Color(white: 0.07))
    }

    /// A heading in the group's own colour with a fine line, then its buttons two by two.
    private func group<Content: View>(_ title: String, _ colour: Color, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                Text(title).font(.caption.weight(.bold)).foregroundStyle(colour)
                Rectangle().fill(colour.opacity(0.5)).frame(height: 1)
            }
            .padding(.horizontal, 10)
            .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: two, spacing: 12) { content() }
        }
        .padding(.bottom, 18)
    }

    // MARK: Shot

    @ViewBuilder private var kind: some View {
        if s.mode == .photo, let kind = s.kind {
            Menu {
                Picker("Kind", selection: Binding(get: { kind }, set: { model.send(.photoKind($0)) })) {
                    ForEach(PhotoKind.allCases, id: \.self) { k in
                        Label { Text(k.title); Text(k.explain) } icon: { Image(systemName: k.symbol) }.tag(k)
                    }
                }
                if kind.isSeries, s.holdStill != nil {
                    Divider()
                    Toggle("Wait until still", isOn: Binding(get: { s.holdStill ?? false }, set: { model.send(.holdStill($0)) }))
                    Toggle("Line up shots (no stand)", isOn: Binding(get: { s.alignShots ?? false }, set: { model.send(.alignShots($0)) }))
                }
            } label: {
                ColumnLabel(symbol: kind.symbol, word: kind.short, on: kind.isSeries)
            }
            .disabled(s.series != nil)
            .columnMenu()
            .accessibilityIdentifier("kindButton")
        }
    }

    @ViewBuilder private var shape: some View {
        if s.mode != .video {
            ColumnButton(symbol: "aspectratio", word: s.shape.title) { model.send(.aspect(s.shape.next)) }
                .accessibilityIdentifier("shapeButton")
        }
    }

    @ViewBuilder private var burst: some View {
        if s.mode == .photo {
            ColumnButton(symbol: "square.stack.3d.up", word: "Burst", on: s.burst) { model.send(.burst(!s.burst)) }
                .accessibilityIdentifier("burstButton")
        }
    }

    @ViewBuilder private var live: some View {
        if s.mode == .photo, s.livePhotoAvailable {
            ColumnButton(symbol: s.livePhoto ? "livephoto" : "livephoto.slash", word: "Live", on: s.livePhoto) {
                model.send(.livePhoto(!s.livePhoto))
            }
            .accessibilityIdentifier("liveButton")
        }
    }

    @ViewBuilder private var blur: some View {
        if s.mode == .photo, s.blurAvailable == true, (s.kind ?? .normal) == .normal {
            ColumnButton(symbol: "camera.aperture", word: "Blur", on: s.blur != nil) {
                model.send(.blur(s.blur == nil ? BlurRules.standard : nil))
            }
            .accessibilityIdentifier("blurButton")
        }
    }

    @ViewBuilder private var frameRate: some View {
        if s.mode == .video, let rates = s.frameRates {
            Menu {
                Picker("Frames per second", selection: Binding(get: { s.frameRate ?? 30 }, set: { model.send(.frameRate($0)) })) {
                    ForEach(rates, id: \.self) { r in Label { Text(FrameRateRules.title(r)); Text(FrameRateRules.explain(r)) } icon: { EmptyView() }.tag(r) }
                }
                if s.stabilize != nil {
                    Toggle("Steady video", isOn: Binding(get: { s.stabilize ?? false }, set: { model.send(.stabilize($0)) }))
                        .accessibilityIdentifier("stabilizeToggle")
                }
            } label: {
                ColumnLabel(symbol: "film", word: "\(s.frameRate ?? 30) fps", on: FrameRateRules.isSlowMotion(s.frameRate ?? 30))
            }
            .disabled(s.recording)
            .columnMenu()
            .accessibilityIdentifier("frameRateMenu")
        }
    }

    @ViewBuilder private var interval: some View {
        if s.mode == .timelapse {
            Menu {
                Picker("Time-lapse", selection: Binding(get: { s.timelapse.interval }, set: { model.send(.timelapseInterval($0)) })) {
                    ForEach(ShootRules.timelapseIntervals, id: \.self) { Text(ShootRules.intervalText($0)).tag($0) }
                }
            } label: {
                ColumnLabel(symbol: "timelapse", word: ShootRules.intervalText(s.timelapse.interval).replacingOccurrences(of: "every ", with: ""),
                            tint: Theme.timer)
            }
            .disabled(s.timelapse.running)
            .columnMenu()
            .accessibilityIdentifier("intervalButton")
        }
    }

    private var flash: some View {
        Menu {
            Picker("Flash", selection: Binding(get: { s.flash }, set: { model.send(.flash($0)) })) {
                ForEach(FlashMode.allCases, id: \.self) { Text($0.title).tag($0) }
            }
        } label: {
            ColumnLabel(symbol: s.flash == .off ? "bolt.slash" : "bolt.fill",
                        word: s.flash == .off ? "Flash" : s.flash == .auto ? "Auto" : "On",
                        tint: s.flash == .off ? .white : Theme.flash)
        }
        .disabled(!s.flashAvailable)
        .columnMenu()
        .accessibilityIdentifier("flashButton")
    }

    // MARK: By itself

    private var timer: some View {
        Menu {
            Picker("Timer", selection: Binding(get: { s.timer }, set: { model.send(.timer($0)) })) {
                ForEach(ShootRules.timers, id: \.self) { Text(ShootRules.timerText($0)).tag($0) }
            }
            if s.torchAvailable == true {
                Toggle("Light blinks before the shot", isOn: Binding(get: { s.lightCue ?? false }, set: { model.send(.lightCue($0)) }))
            }
            if s.framingGuide != nil {
                Toggle("Say where to stand", isOn: Binding(get: { s.framingGuide ?? false }, set: { model.send(.framingGuide($0)) }))
            }
        } label: {
            ColumnLabel(symbol: "timer", word: s.timer == 0 ? "Timer" : "\(s.timer) s", tint: s.timer == 0 ? .white : Theme.timer,
                        on: s.framingGuide == true)
        }
        .columnMenu()
        .accessibilityIdentifier("timerButton")
    }

    @ViewBuilder private var handsFree: some View {
        if s.mode == .photo, s.cheese != nil {
            Menu {
                Toggle("Say cheese", isOn: Binding(get: { s.cheese ?? false }, set: { model.send(.cheese($0)) }))
                Toggle("Raise a hand: 3 s timer", isOn: Binding(get: { s.raiseHand ?? false }, set: { model.send(.raiseHand($0)) }))
            } label: {
                ColumnLabel(symbol: "hand.raised", word: "Hands-free", on: s.cheese == true || s.raiseHand == true)
            }
            .columnMenu()
            .accessibilityIdentifier("handsFreeButton")
        }
    }

    @ViewBuilder private var movement: some View {
        if s.mode == .photo, s.holdStill != nil {
            ColumnButton(symbol: "figure.walk.motion", word: "Movement", tint: s.motionWatch != nil || model.drawingMotion ? Theme.motion : .white,
                         on: s.motionWatch != nil || model.drawingMotion) {
                model.following = false
                model.drawingMotion.toggle()
            }
            .accessibilityIdentifier("motionButton")
        }
    }

    @ViewBuilder private var follow: some View {
        if s.holdStill != nil {
            ColumnButton(symbol: "scope", word: "Follow", on: model.following || s.tracking != nil) {
                if s.tracking != nil { model.send(.stopTracking) } else { model.drawingMotion = false; model.following.toggle() }
            }
            .accessibilityIdentifier("followButton")
        }
    }

    // MARK: Tools, last photo

    /// Pro in its own purple, shaped like its neighbours; a white dot when anything is set by hand.
    private var pro: some View {
        Button { showPro.toggle() } label: {
            VStack(spacing: 0) {
                Image(systemName: "slider.horizontal.3").font(.title3).frame(width: 34, height: 22)
                    .background(Theme.pro, in: Capsule())
                    .overlay(alignment: .topTrailing) {
                        if !s.manual.allAuto || s.raw {
                            Circle().fill(.white).frame(width: 9, height: 9).overlay(Circle().fill(Theme.pro).padding(2)).offset(x: 4, y: -3)
                                .accessibilityIdentifier("proDot")
                        }
                    }
                Text("Pro").font(.caption2.weight(.bold)).lineLimit(1)
            }
            .frame(width: 80)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("proButton")
    }

    private var photos: some View {
        Button { showPhotos = true } label: {
            VStack(spacing: 2) {
                LastPhoto(model: model)
                Text("Photos").font(.caption2).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(width: 48)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("photosButton")
    }
}

struct ColumnLabel: View {
    let symbol: String
    let word: String
    var tint: Color = .white
    /// Switched on (burst, Live Photo): a light circle behind the sign.
    var on = false
    var body: some View {
        // 0.7: same sign and word sizes, less air: the sign's box is 22 high (was 28), nothing between sign and word.
        VStack(spacing: 0) {
            Image(systemName: symbol).font(.title3).frame(width: 34, height: 22)
                .background(on ? Color.white.opacity(0.28) : .clear, in: Capsule())
            Text(word).font(.caption2).lineLimit(1).minimumScaleFactor(0.7)
        }
        .foregroundStyle(tint)
        .frame(width: 80)
        .contentShape(Rectangle())
    }
}

extension View {
    /// 0.7: on the Mac a menu drew its own grey button with the sign beside the word (Flash, Timer, Normal …),
    /// unlike Burst or Live next to it. This keeps our own look — sign above word — on the Mac too.
    @ViewBuilder func columnMenu() -> some View {
        #if os(macOS)
        self.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
        #else
        self
        #endif
    }
}

struct ColumnButton: View {
    let symbol: String
    let word: String
    var tint: Color = .white
    var on = false
    let action: () -> Void
    var body: some View {
        Button(action: action) { ColumnLabel(symbol: symbol, word: word, tint: tint, on: on) }.buttonStyle(.plain)
    }
}

/// Darkens the parts the chosen shape cuts off.
struct ShapeBands: View {
    let shape: AspectRatio
    let size: CGSize
    var body: some View {
        let keep = shape.keep(width: size.width, height: size.height)
        Canvas { ctx, sz in
            var p = Path(CGRect(origin: .zero, size: sz))
            p.addRect(keep)
            ctx.fill(p, with: .color(.black.opacity(0.55)), style: FillStyle(eoFill: true))
            if keep.size != sz { ctx.stroke(Path(keep), with: .color(.white.opacity(0.7)), lineWidth: 1) }
        }
        .accessibilityIdentifier("shapeBands")
    }
}

struct HelpersMenu: View {
    @Bindable var model: RemoteModel
    var body: some View {
        Menu {
            Picker("Grid", selection: Binding(get: { model.helpers.grid ? model.helpers.gridKind : nil }, set: { k in
                if let k { model.helpers.gridKind = k; model.helpers.grid = true } else { model.helpers.grid = false }
            })) {
                ForEach(GridKind.allCases, id: \.self) { Text($0.title).tag(Optional($0)) }
                Text("Off").tag(Optional<GridKind>.none)
            }
            .pickerStyle(.menu)
            Toggle("Level", isOn: $model.helpers.level)
            Toggle("Sharpness marks", isOn: $model.helpers.peaking)
            Picker("Mark colour", selection: $model.helpers.peakColour) {
                ForEach(MarkColour.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.menu)
            Toggle("Too-bright stripes", isOn: $model.helpers.zebra)
            Toggle("Brightness graph", isOn: $model.helpers.histogram)
        } label: {
            ColumnLabel(symbol: "square.grid.3x3", word: "Helpers")
        }
        .columnMenu()
        .accessibilityIdentifier("helpersButton")
    }
}

/// Press = take it (after the timer, if one is set). Hold = a 3-second timer just for this shot (0.3);
/// the words "Hold: 3 s timer" under it say so on the screen.
struct ShutterButton: View {
    let state: CameraState
    let action: () -> Void
    let hold: () -> Void
    var body: some View {
        let running = state.recording || state.timelapse.running
        VStack(spacing: 3) {
            ring
            if Keys.shared.present { KeyCap(text: "space").foregroundStyle(.white.opacity(0.9)).accessibilityIdentifier("shutterKey") }
            Text("Hold: \(ShootRules.holdTimer) s timer")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Theme.timer)
                .opacity(running || state.countdown != nil ? 0 : 1)
                .accessibilityIdentifier("shutterHoldHint")
        }
    }

    @ViewBuilder private var ring: some View {
        let running = state.recording || state.timelapse.running
        let inner: Color = switch state.mode {
        case .photo: .white
        case .video: Theme.record
        case .timelapse: Theme.timer
        }
        ZStack {
            Circle().stroke(.white, lineWidth: 4).frame(width: 70, height: 70)
            if running {
                RoundedRectangle(cornerRadius: 6).fill(inner).frame(width: 28, height: 28)
            } else {
                Circle().fill(inner).frame(width: 56, height: 56)
            }
        }
        .contentShape(Circle())
        // A hold of half a second starts the 3-second timer; a quick tap is the usual shutter.
        .onLongPressGesture(minimumDuration: 0.5) { hold() }
        .onTapGesture { action() }
        .accessibilityElement()
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(running ? "Stop" : state.mode == .photo ? "Take photo" : "Start")
        .accessibilityAction { action() }
        .accessibilityAction(named: "\(ShootRules.holdTimer)-second timer") { hold() }
        .accessibilityIdentifier("shutterButton")
    }
}

struct ModeSwitch: View {
    let mode: CaptureMode
    let locked: Bool
    let pick: (CaptureMode) -> Void
    var body: some View {
        // 0.8: one row of three (three rows before).
        HStack(spacing: 2) {
            ForEach(CaptureMode.allCases, id: \.self) { m in
                Button { pick(m) } label: {
                    Text(m.title)
                        .font(.caption.weight(m == mode ? .bold : .regular))
                        .foregroundStyle(m == mode ? .white : .white.opacity(0.55))
                        // One line always; at larger text sizes the words shrink a little rather than wrap.
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .padding(.horizontal, 6).frame(height: 22)
                        .background(m == mode ? Color.white.opacity(0.18) : .clear, in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(locked && m != mode)
                .accessibilityIdentifier("mode-\(m.rawValue)")
            }
        }
    }
}

struct LastPhoto: View {
    let model: RemoteModel
    var body: some View {
        Group {
            if let p = model.photos.first, let img = PlatformImage.load(p.url) {
                img.resizable().scaledToFill()
            } else if model.demo {
                DemoScene()
            } else {
                Image(systemName: "photo.on.rectangle").font(.title3).frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.white.opacity(0.1))
            }
        }
        .frame(width: 42, height: 42)
        .clipShape(RoundedRectangle(cornerRadius: 7))
        .overlay(RoundedRectangle(cornerRadius: 7).stroke(Theme.main, lineWidth: 2))
    }
}

// MARK: looking for the iPhone

struct LookingView: View {
    @Bindable var model: RemoteModel
    @Binding var showSettings: Bool

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Label("Open AMS Camera on the iPhone.", systemImage: "1.circle")
                    Label("Keep both close, with Wi-Fi and Bluetooth on — no network needed.", systemImage: "2.circle")
                }
                Section("iPhones nearby") {
                    if model.found.isEmpty {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text("Looking…").foregroundStyle(.secondary)
                        }
                    }
                    ForEach(model.found) { f in
                        HStack {
                            Label(f.name, systemImage: "iphone")
                            Spacer()
                            if case .connecting(f.name) = model.link {
                                ProgressView()
                            } else {
                                Button("Connect") { model.connect(f) }
                                    .buttonStyle(MainButtonStyle())
                                    .accessibilityIdentifier("connectButton")
                            }
                        }
                    }
                }
            }
            .navigationTitle("Looking for your iPhone…")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { showSettings = true } label: { Label("Settings", systemImage: "gearshape").labelStyle(.titleAndIcon) }
                        .accessibilityIdentifier("settingsButton")
                }
            }
        }
    }
}

/// A short white blink over the live picture each time the iPhone takes a photo (0.4).
struct ShutterBlink: View {
    let count: Int
    @State private var on = false

    var body: some View {
        Color.white.opacity(on ? 0.85 : 0)
            .onChange(of: count) {
                on = true
                withAnimation(.easeOut(duration: 0.2)) { on = false }
            }
            .accessibilityHidden(true)
    }
}
