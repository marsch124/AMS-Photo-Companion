import SwiftUI
#if os(macOS)
import AppKit
#endif
#if os(iOS)
import AVFoundation
import PhotoCore

/// The iPhone screen. Alone: a simple camera. Steered: the picture dimmed, "Steered by iPad" and what is going on.
struct CameraScreen: View {
    @Bindable var engine: CameraEngine
    let demo: Bool
    @State private var showSettings = false
    @AppStorage("dimWhileSteered") private var dim = true

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            Group {
                if demo { DemoScene() } else { PreviewView(engine: engine) }
            }
            .ignoresSafeArea()
            GeometryReader { g in
                let r = fitted(CGSize(width: engine.state.aspect, height: 1), in: g.size)
                ShapeBands(shape: engine.state.mode == .video ? .sixteenNine : engine.state.shape, size: r.size)
                    .frame(width: r.width, height: r.height).offset(x: r.minX, y: r.minY)
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            if engine.steered && dim { Color.black.opacity(0.6).ignoresSafeArea() }
            if engine.steered { steered } else { alone }
            VStack(spacing: 8) {
                if engine.state.framingGuide == true, let f = engine.state.framing {
                    Text(f.text).font(.title.weight(.bold))
                        .foregroundStyle(f.allIn ? Theme.level : .white)
                        .padding(.horizontal, 14).padding(.vertical, 6)
                        .background(.black.opacity(0.6), in: Capsule())
                        .accessibilityIdentifier("framingText")
                }
                if let n = engine.state.binned, n > 0 {
                    HStack(spacing: 8) {
                        Text(BinRules.line(n)).font(.footnote).foregroundStyle(.white)
                        Button("Delete") { engine.run(.deleteBinned) }.buttonStyle(MainButtonStyle())
                            .accessibilityIdentifier("phoneDeleteBinned")
                        Button("Keep them") { engine.run(.keepBinned) }.font(.footnote).foregroundStyle(.white)
                    }
                    .padding(8).background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 10))
                }
                Spacer()
            }
            .padding(.top, 60)
            if let c = engine.state.countdown {
                Text("\(c)").font(.system(size: 140, weight: .bold, design: .rounded)).foregroundStyle(Theme.timer)
                    .accessibilityIdentifier("countdown")
            }
            if !engine.cameraAllowed {
                ContentUnavailableView("Camera is off", systemImage: "camera",
                                       description: Text("Allow the camera for AMS Camera in the iPhone's Settings › Privacy › Camera."))
                    .background(.black)
            }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showSettings) { SettingsView(remote: nil) }
    }

    private var alone: some View {
        VStack {
            HStack {
                Text("Open AMS Camera on your iPad or Mac to steer this iPhone.")
                    .font(.footnote).foregroundStyle(.white)
                    .padding(8).background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 8))
                Spacer()
                Button { showSettings = true } label: {
                    VStack(spacing: 2) { Image(systemName: "gearshape").font(.title3); Text("Settings").font(.caption2) }
                }
                .foregroundStyle(.white)
                .accessibilityIdentifier("settingsButton")
            }
            .padding(.horizontal)
            Spacer()
            if let n = engine.note { Pill(text: n) }
            HStack(spacing: 6) {
                let s = engine.state
                let chosen = LensRules.selected(zoom: s.zoom, in: s.lenses)
                ForEach(s.lenses, id: \.self) { lens in
                    let on = lens == chosen
                    Button { engine.run(.setZoom(lens.factor)) } label: {
                        Text(LensRules.label(on ? s.zoom : lens.factor, selected: on))
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(on ? .black : .white)
                            .frame(width: 38, height: 38)
                            .background(on ? Color.white : Color.black.opacity(0.5), in: Circle())
                    }
                }
                if engine.state.mode != .video {
                    Button { engine.run(.aspect(engine.state.shape.next)) } label: {
                        Text(engine.state.shape.title).font(.footnote.weight(.semibold)).foregroundStyle(.white)
                            .frame(width: 48, height: 38).background(.black.opacity(0.5), in: Capsule())
                    }
                    .accessibilityIdentifier("shapeButton")
                }
            }
            ModeSwitch(mode: engine.state.mode, locked: engine.state.recording || engine.state.timelapse.running) { engine.run(.mode($0)) }
                .frame(maxWidth: .infinity)
            ShutterButton(state: engine.state) { engine.run(.shutter) } hold: { engine.run(.timedShutter(ShootRules.holdTimer)) }
                .padding(.bottom, 20)
        }
    }

    private var steered: some View {
        let s = engine.state
        return VStack(spacing: 14) {
            Spacer()
            Image(systemName: engine.remoteName == "Mac" ? "macbook" : engine.remoteName == "iPad" ? "ipad.landscape" : "macbook.and.ipad").font(.system(size: 54))
            Text("Steered by \(engine.remoteName)").font(.title2.weight(.semibold))
                .accessibilityIdentifier("steeredLabel")
            if s.recording { Pill(text: "Recording \(ShootRules.clock(s.recordingSeconds))", symbol: "record.circle", tint: Theme.record) }
            if s.timelapse.running { Pill(text: "Time-lapse · \(s.timelapse.taken) taken", symbol: "timelapse", tint: Theme.timer) }
            if let series = s.series { Pill(text: series.text, symbol: series.kind.symbol).accessibilityIdentifier("seriesPill") }
            Text(s.photosTaken == 1 ? "1 photo taken" : "\(s.photosTaken) photos taken").font(.subheadline).foregroundStyle(.white.opacity(0.8))
            if let n = engine.note { Pill(text: n) }
            Spacer()
            Text("Keep this app open — the camera stops when it closes.").font(.footnote).foregroundStyle(.white.opacity(0.7))
            Button("Disconnect") { engine.disconnect() }
                .buttonStyle(MainButtonStyle())
                .accessibilityIdentifier("disconnectButton")
                .padding(.bottom, 24)
        }
        .foregroundStyle(.white)
        .multilineTextAlignment(.center)
        .padding()
    }
}

/// The camera picture on the iPhone itself.
struct PreviewView: UIViewRepresentable {
    let engine: CameraEngine

    func makeUIView(context: Context) -> Host { Host(engine: engine) }
    func updateUIView(_ view: Host, context: Context) { view.attach() }

    final class Host: UIView {
        let engine: CameraEngine
        let preview: AVCaptureVideoPreviewLayer
        private var coordinator: AVCaptureDevice.RotationCoordinator?
        private var watch: NSKeyValueObservation?

        init(engine: CameraEngine) {
            self.engine = engine
            preview = AVCaptureVideoPreviewLayer(session: engine.session)
            preview.videoGravity = .resizeAspect
            super.init(frame: .zero)
            layer.addSublayer(preview)
            backgroundColor = .black
        }
        required init?(coder: NSCoder) { fatalError() }

        override func layoutSubviews() {
            super.layoutSubviews()
            preview.frame = bounds
            attach()
        }

        func attach() {
            guard coordinator == nil, let dev = engine.captureDevice else {
                if engine.captureDevice == nil { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.attach() } }
                return
            }
            let c = AVCaptureDevice.RotationCoordinator(device: dev, previewLayer: preview)
            coordinator = c
            watch = c.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.initial, .new]) { [weak self] c, _ in
                DispatchQueue.main.async { self?.preview.connection?.videoRotationAngle = c.videoRotationAngleForHorizonLevelPreview }
            }
        }
    }
}
#endif

/// An invented picture for the demo mode (screen tests, guide pictures): a hill, a sun and a tree.
struct DemoScene: View {
    var shift: Double = 0

    @MainActor static func cgImage(width: Int, height: Int, shift: Double = 0) -> CGImage? {
        let r = ImageRenderer(content: DemoScene(shift: shift).frame(width: CGFloat(width), height: CGFloat(height)))
        r.scale = 1
        return r.cgImage
    }

    /// A grey copy, as the iPhone makes from the camera.
    @MainActor static func gray(width: Int, height: Int) -> [UInt8]? {
        guard let img = cgImage(width: width, height: height) else { return nil }
        var px = [UInt8](repeating: 0, count: width * height)
        guard let ctx = CGContext(data: &px, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                  space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: width, height: height))
        return px
    }

    @MainActor static func png(width: Int, height: Int, shift: Double) -> Data? {
        guard let img = cgImage(width: width, height: height, shift: shift) else { return nil }
        #if os(iOS)
        return UIImage(cgImage: img).pngData()
        #else
        return NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])
        #endif
    }

    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
                Gradient(colors: [Color(red: 0.45, green: 0.66, blue: 0.92), Color(red: 0.85, green: 0.90, blue: 0.97)]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: h * 0.6)))
            ctx.fill(Path(ellipseIn: CGRect(x: w * (0.68 - shift), y: h * (0.12 + shift), width: w * 0.16, height: w * 0.16)), with: .color(.white))
            var hill = Path()
            hill.move(to: CGPoint(x: 0, y: h * 0.62))
            hill.addCurve(to: CGPoint(x: w, y: h * 0.55), control1: CGPoint(x: w * 0.3, y: h * 0.45), control2: CGPoint(x: w * 0.6, y: h * 0.7))
            hill.addLine(to: CGPoint(x: w, y: h)); hill.addLine(to: CGPoint(x: 0, y: h)); hill.closeSubpath()
            ctx.fill(hill, with: .color(Color(red: 0.30, green: 0.55, blue: 0.28)))
            ctx.fill(Path(CGRect(x: w * 0.27, y: h * 0.42, width: w * 0.04, height: h * 0.2)), with: .color(Color(red: 0.40, green: 0.27, blue: 0.16)))
            ctx.fill(Path(ellipseIn: CGRect(x: w * 0.17, y: h * 0.24, width: w * 0.24, height: h * 0.24)), with: .color(Color(red: 0.20, green: 0.45, blue: 0.22)))
            ctx.fill(Path(ellipseIn: CGRect(x: w * 0.5, y: h * 0.7, width: w * 0.3, height: h * 0.14)), with: .color(Color(red: 0.75, green: 0.55, blue: 0.35)))
        }
    }
}
