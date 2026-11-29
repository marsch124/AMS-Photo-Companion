#if os(iOS)
import AVFoundation
import CoreMotion
import Observation
import Photos
import PhotoCore
import UIKit

/// The iPhone's camera: runs the capture, follows the remote's commands, sends the live picture,
/// the picture checks and every photo.
@Observable
final class CameraEngine: NSObject, @unchecked Sendable {
    // What the screens read (main queue only).
    var state = CameraState()
    var steered = false
    var remoteName = "iPad"
    var cameraAllowed = true
    var note: String?

    @ObservationIgnored let session = AVCaptureSession()
    @ObservationIgnored let server = CameraServer()
    @ObservationIgnored let queue = DispatchQueue(label: "amsphoto.camera")
    @ObservationIgnored let frameQueue = DispatchQueue(label: "amsphoto.frames")
    @ObservationIgnored var device: AVCaptureDevice?
    @ObservationIgnored var input: AVCaptureDeviceInput?
    @ObservationIgnored let photoOutput = AVCapturePhotoOutput()
    @ObservationIgnored let videoOutput = AVCaptureVideoDataOutput()
    @ObservationIgnored let audioOutput = AVCaptureAudioDataOutput()
    @ObservationIgnored var audioInput: AVCaptureDeviceInput?
    @ObservationIgnored let encoder = VideoEncoder()
    @ObservationIgnored var rotation: AVCaptureDevice.RotationCoordinator?
    @ObservationIgnored var rotationWatch: NSKeyValueObservation?
    @ObservationIgnored var captureAngle: CGFloat = 90
    @ObservationIgnored var zoomMultiplier: Double = 1
    @ObservationIgnored var overlays = OverlaySet()
    @ObservationIgnored var frameCount = 0
    @ObservationIgnored var processors: [Int64: PhotoProcessor] = [:]
    @ObservationIgnored let motion = CMMotionManager()
    @ObservationIgnored var countdownTask: Task<Void, Never>?
    @ObservationIgnored var timelapseTimer: Timer?
    @ObservationIgnored var recordClock: Timer?
    @ObservationIgnored var writer: MovieWriter?
    @ObservationIgnored var configured = false
    @ObservationIgnored var lastSent: CameraState?
    @ObservationIgnored var hot = false
    // 0.5
    @ObservationIgnored let cheeseListener = CheeseListener()
    @ObservationIgnored let handWatcher = HandWatcher()
    @ObservationIgnored var watchHands = false      // frame queue only
    @ObservationIgnored var lastPixels: CVPixelBuffer?  // frame queue only
    @ObservationIgnored var seriesRunning = false
    @ObservationIgnored var seriesShots: [Int64: SeriesShot] = [:]  // camera queue only
    // 0.6
    @ObservationIgnored var steadinessValue: Double = 1          // main
    @ObservationIgnored var previewEvery = 1                     // frame queue
    @ObservationIgnored var chosenFrameRate = 30                 // camera queue
    @ObservationIgnored var stabilizeOn = false                  // camera queue
    @ObservationIgnored var watch: MotionWatch?                  // frame queue
    @ObservationIgnored var previousGray: [UInt8]?               // frame queue
    @ObservationIgnored var movementPausedUntil = Date.distantPast // frame queue
    @ObservationIgnored let follower = Follower()                // frame queue
    @ObservationIgnored var framingOn = false                    // frame queue
    @ObservationIgnored let framer = Framer()                    // frame queue

    var captureDevice: AVCaptureDevice? { device }

    // MARK: start

    func start() {
        UIApplication.shared.isIdleTimerDisabled = true
        UIDevice.current.isBatteryMonitoringEnabled = true
        server.onConnected = { [weak self] on in self?.linkChanged(on) }
        server.onRemotes = { [weak self] names in
            guard let self else { return }
            self.remoteName = ListFormatter.localizedString(byJoining: names.isEmpty ? ["iPad"] : names)
            self.state.remotes = names
            self.publish()
        }
        cheeseListener.heard = { [weak self] in self?.handsFreeShot(seconds: 0) }
        handWatcher.seen = { [weak self] in self?.handsFreeShot(seconds: ShootRules.holdTimer) }
        server.onFrame = { [weak self] kind, data in self?.received(kind, data) }
        server.start()
        watchDevice()
        AVCaptureDevice.requestAccess(for: .video) { [weak self] ok in
            guard let self else { return }
            DispatchQueue.main.async { self.cameraAllowed = ok }
            guard ok else { return }
            self.queue.async { self.configure(); self.session.startRunning() }
        }
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { _ in }
    }

    /// Called when the app comes back to the front.
    func resume() {
        queue.async { if self.configured, !self.session.isRunning { self.session.startRunning() } }
        server.start()
    }

    func configure() {
        guard !configured else { return }
        session.beginConfiguration()
        session.sessionPreset = .photo
        let types: [AVCaptureDevice.DeviceType] = [.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera, .builtInWideAngleCamera]
        let found = AVCaptureDevice.DiscoverySession(deviceTypes: types, mediaType: .video, position: .back).devices
        guard let dev = types.lazy.compactMap({ t in found.first { $0.deviceType == t } }).first,
              let inp = try? AVCaptureDeviceInput(device: dev), session.canAddInput(inp) else {
            session.commitConfiguration(); return
        }
        session.addInput(inp)
        device = dev; input = inp
        if session.canAddOutput(photoOutput) { session.addOutput(photoOutput) }
        videoOutput.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]
        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.setSampleBufferDelegate(self, queue: frameQueue)
        if session.canAddOutput(videoOutput) { session.addOutput(videoOutput) }
        photoOutput.maxPhotoQualityPrioritization = .quality
        setPhotoSize()
        session.commitConfiguration()
        configured = true

        // Which lens buttons this iPhone gets.
        zoomMultiplier = Double(dev.displayVideoZoomFactorMultiplier)
        let hasUltraWide = dev.constituentDevices.contains { $0.deviceType == .builtInUltraWideCamera }
        let tele = dev.virtualDeviceSwitchOverVideoZoomFactors.map { $0.doubleValue * zoomMultiplier }.filter { $0 > 1.05 }
        let lenses = LensRules.buttons(hasUltraWide: hasUltraWide, teleFactors: tele)
        let rot = AVCaptureDevice.RotationCoordinator(device: dev, previewLayer: nil)
        rotation = rot
        rotationWatch = rot.observe(\.videoRotationAngleForHorizonLevelCapture, options: [.initial, .new]) { [weak self] r, _ in
            self?.queue.async { self?.applyRotation(r.videoRotationAngleForHorizonLevelCapture) }
        }
        let minZ = Double(dev.minAvailableVideoZoomFactor) * zoomMultiplier
        let maxZ = min(Double(dev.maxAvailableVideoZoomFactor), 15 / zoomMultiplier) * zoomMultiplier
        let startZoom = 1.0
        try? dev.lockForConfiguration()
        dev.videoZoomFactor = CGFloat(LensRules.deviceZoom(display: startZoom, multiplier: zoomMultiplier))
        if dev.isFocusModeSupported(.continuousAutoFocus) { dev.focusMode = .continuousAutoFocus }
        if dev.isExposureModeSupported(.continuousAutoExposure) { dev.exposureMode = .continuousAutoExposure }
        dev.unlockForConfiguration()
        let fmt = dev.activeFormat
        update {
            $0.lenses = lenses
            $0.zoom = startZoom
            $0.minZoom = minZ; $0.maxZoom = max(maxZ, minZ + 1)
            $0.flashAvailable = dev.hasFlash
            $0.livePhotoAvailable = self.photoOutput.isLivePhotoCaptureSupported
            $0.rawAvailable = !self.photoOutput.availableRawPhotoPixelFormatTypes.isEmpty
            $0.biasRange = dev.minExposureTargetBias...dev.maxExposureTargetBias
            $0.manual.isoRange = fmt.minISO...fmt.maxISO
            $0.manual.shutterRange = fmt.minExposureDuration.seconds...min(fmt.maxExposureDuration.seconds, 1)
            $0.deviceName = "iPhone"
            $0.kind = .normal
            $0.lightCue = false
            $0.torchAvailable = dev.hasTorch
            $0.cheese = false
            $0.cheeseAvailable = true
            $0.raiseHand = false
            $0.holdStill = false
            $0.alignShots = true
            $0.framingGuide = false
            $0.frameRate = 30
            $0.frameRates = self.frameRatesAvailable(dev)
            $0.stabilize = false
            $0.blurAvailable = true
            $0.binned = self.binnedList.count
        }
    }

    func setPhotoSize() {
        guard let dev = device else { return }
        if let biggest = dev.activeFormat.supportedMaxPhotoDimensions.max(by: { $0.width * $0.height < $1.width * $1.height }) {
            photoOutput.maxPhotoDimensions = biggest
        }
        photoOutput.isLivePhotoCaptureEnabled = photoOutput.isLivePhotoCaptureSupported
        if photoOutput.isAppleProRAWSupported { photoOutput.isAppleProRAWEnabled = true }
    }

    func applyRotation(_ angle: CGFloat) {
        guard writer == nil else { return }  // never turn the picture while a video records
        captureAngle = angle
        if let c = videoOutput.connection(with: .video), c.isVideoRotationAngleSupported(angle) { c.videoRotationAngle = angle }
        encoder.requestKeyFrame()
    }

    // MARK: device watch (battery, heat, level)

    func watchDevice() {
        let nc = NotificationCenter.default
        nc.addObserver(forName: UIDevice.batteryLevelDidChangeNotification, object: nil, queue: .main) { [weak self] _ in self?.readDevice() }
        nc.addObserver(forName: UIDevice.batteryStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in self?.readDevice() }
        nc.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in self?.readDevice() }
        readDevice()
        if motion.isDeviceMotionAvailable {
            motion.deviceMotionUpdateInterval = 0.1
            motion.startDeviceMotionUpdates(to: .main) { [weak self] m, _ in
                guard let self, let m, case let g = m.gravity else { return }
                self.motionTick(m)
                let t = LevelRules.tilt(gravityX: g.x, gravityY: g.y).map { ($0 * 10).rounded() / 10 }
                if t != self.state.tilt { self.state.tilt = t; self.publish() }
            }
        }
    }

    func readDevice() {
        let level = UIDevice.current.batteryLevel
        let st = UIDevice.current.batteryState
        let heat: Heat = switch ProcessInfo.processInfo.thermalState {
        case .nominal: .normal
        case .fair: .fair
        case .serious: .serious
        default: .critical
        }
        if heat.isHot != hot {
            hot = heat.isHot
            queue.async {
                self.encoder.longSide = self.hot ? 960 : 1280
                self.encoder.bitrate = self.hot ? 2_000_000 : 4_000_000
                self.encoder.reset()
            }
        }
        state.battery = level < 0 ? nil : Int((level * 100).rounded())
        state.charging = st == .charging || st == .full
        state.heat = heat
        publish()
    }

    // MARK: link

    func linkChanged(_ on: Bool) {
        steered = on
        if on {
            server.line?.send(.hello(Hello(deviceName: "iPhone", role: .camera)))
            lastSent = nil
            queue.async { self.encoder.reset() }
            publish()
        } else {
            remoteName = "iPad"
        }
    }

    func received(_ kind: Wire.Kind, _ data: Data) {
        guard kind == .message, let msg = Wire.decodeMessage(data) else { return }
        switch msg {
        case let .hello(h): remoteName = h.deviceName
        case let .command(c): run(c)
        default: break
        }
    }

    /// Sends the state when it changed (main queue).
    func publish() {
        guard steered, state != lastSent else { return }
        lastSent = state
        server.line?.send(.state(state))
    }

    func update(_ change: @escaping (inout CameraState) -> Void) {
        DispatchQueue.main.async { change(&self.state); self.publish() }
    }

    func say(_ text: String) {
        DispatchQueue.main.async {
            self.note = text
            self.server.line?.send(.note(text))
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { if self.note == text { self.note = nil } }
        }
    }

    func disconnect() { server.disconnect() }

    // MARK: commands (from the remote, or from the iPhone's own buttons)

    func run(_ command: Command) {
        switch command {
        case .shutter: shutter()
        case let .timedShutter(s): shutter(seconds: s)
        case .cancelCountdown: cancelCountdown()
        case let .setZoom(z): setZoom(z)
        case let .focus(x, y): focus(x: x, y: y)
        case let .lock(on): lock(on)
        case let .exposureBias(b): configureDevice { d in
                let v = min(max(b, d.minExposureTargetBias), d.maxExposureTargetBias)
                d.setExposureTargetBias(v)
                self.update { $0.exposureBias = v }
            }
        case let .mode(m): setMode(m)
        case let .flash(f): state.flash = f; publish()
        case let .timer(t): state.timer = t; publish()
        case let .burst(on): state.burst = on; if on { state.livePhoto = false; state.kind = .normal }; publish()
        case let .livePhoto(on): state.livePhoto = on && state.livePhotoAvailable; if on { state.burst = false; state.kind = .normal }; publish()
        case let .raw(on): state.raw = on && state.rawAvailable; publish()
        case let .iso(v): state.manual.isoAuto = v == nil; if let v { state.manual.iso = v }; applyExposure()
        case let .shutterSpeed(v): state.manual.shutterAuto = v == nil; if let v { state.manual.shutter = v }; applyExposure()
        case let .whiteBalance(k): state.manual.whiteBalanceAuto = k == nil; if let k { state.manual.kelvin = k }; applyWhiteBalance()
        case let .manualFocus(p): state.manual.focusAuto = p == nil; if let p { state.manual.lensPosition = p }; applyFocus()
        case .allAuto:
            state.manual = { var m = ManualState(); m.isoRange = state.manual.isoRange; m.shutterRange = state.manual.shutterRange; return m }()
            state.locked = false
            applyExposure(); applyWhiteBalance(); applyFocus()
            run(.exposureBias(0))
        case let .timelapseInterval(s): state.timelapse.interval = s; publish()
        case let .overlays(set): queue.async { self.overlays = set }
        case .keyFrame: queue.async { self.encoder.requestKeyFrame() }
        case let .aspect(a): state.shape = a
        case let .photoKind(k):
            guard !seriesRunning else { break }
            state.kind = k
            if k.isSeries { state.burst = false; state.livePhoto = false; if state.blur != nil { run06(.blur(nil)) } }
        case let .lightCue(on): state.lightCue = on && (state.torchAvailable ?? false)
        case let .cheese(on): setCheese(on)
        case let .raiseHand(on):
            state.raiseHand = on
            frameQueue.async { self.watchHands = on }
        case let .whiteAt(x, y): whiteFrom(x: x, y: y)
        case .holdStill, .alignShots, .motionWatch, .track, .stopTracking, .framingGuide,
             .frameRate, .stabilize, .blur, .binPhotos, .deleteBinned, .keepBinned:
            run06(command)
        }
        publish()
    }

    func configureDevice(_ work: @escaping (AVCaptureDevice) -> Void) {
        queue.async {
            guard let d = self.device, (try? d.lockForConfiguration()) != nil else { return }
            work(d)
            d.unlockForConfiguration()
        }
    }

    func setZoom(_ display: Double) {
        let z = LensRules.clamp(display, min: state.minZoom, max: state.maxZoom)
        state.zoom = z
        let m = zoomMultiplier
        configureDevice { d in
            let f = CGFloat(LensRules.deviceZoom(display: z, multiplier: m))
            d.videoZoomFactor = min(max(f, d.minAvailableVideoZoomFactor), d.maxAvailableVideoZoomFactor)
        }
    }

    func focus(x: Double, y: Double) {
        let p = PointRules.sensorPoint(x: x, y: y, rotation: Double(captureAngle))
        let point = CGPoint(x: p.x, y: p.y)
        state.locked = false
        let manual = state.manual
        configureDevice { d in
            if manual.focusAuto, d.isFocusPointOfInterestSupported {
                d.focusPointOfInterest = point
                if d.isFocusModeSupported(.continuousAutoFocus) { d.focusMode = .continuousAutoFocus }
            }
            if manual.isoAuto && manual.shutterAuto, d.isExposurePointOfInterestSupported {
                d.exposurePointOfInterest = point
                if d.isExposureModeSupported(.continuousAutoExposure) { d.exposureMode = .continuousAutoExposure }
            }
        }
    }

    func lock(_ on: Bool) {
        state.locked = on
        let manual = state.manual
        configureDevice { d in
            if on {
                if manual.focusAuto, d.isFocusModeSupported(.locked) { d.focusMode = .locked }
                if manual.isoAuto && manual.shutterAuto, d.isExposureModeSupported(.locked) { d.exposureMode = .locked }
            } else {
                if manual.focusAuto, d.isFocusModeSupported(.continuousAutoFocus) { d.focusMode = .continuousAutoFocus }
                if manual.isoAuto && manual.shutterAuto, d.isExposureModeSupported(.continuousAutoExposure) { d.exposureMode = .continuousAutoExposure }
            }
        }
    }

    func applyExposure() {
        let m = state.manual
        configureDevice { d in
            if m.isoAuto && m.shutterAuto {
                if d.isExposureModeSupported(.continuousAutoExposure) { d.exposureMode = .continuousAutoExposure }
                return
            }
            guard d.isExposureModeSupported(.custom) else { return }
            let f = d.activeFormat
            let iso = m.isoAuto ? d.iso : min(max(m.iso, f.minISO), f.maxISO)
            let dur = m.shutterAuto ? d.exposureDuration
                : CMTime(seconds: min(max(m.shutter, f.minExposureDuration.seconds), f.maxExposureDuration.seconds), preferredTimescale: 1_000_000)
            d.setExposureModeCustom(duration: dur, iso: iso, completionHandler: nil)
        }
    }

    func applyWhiteBalance() {
        let m = state.manual
        configureDevice { d in
            if m.whiteBalanceAuto {
                if d.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) { d.whiteBalanceMode = .continuousAutoWhiteBalance }
                return
            }
            guard d.isLockingWhiteBalanceWithCustomDeviceGainsSupported else { return }
            var g = d.deviceWhiteBalanceGains(for: .init(temperature: m.kelvin, tint: 0))
            let top = d.maxWhiteBalanceGain
            g.redGain = min(max(g.redGain, 1), top); g.greenGain = min(max(g.greenGain, 1), top); g.blueGain = min(max(g.blueGain, 1), top)
            d.setWhiteBalanceModeLocked(with: g, completionHandler: nil)
        }
    }

    func applyFocus() {
        let m = state.manual
        configureDevice { d in
            if m.focusAuto {
                if d.isFocusModeSupported(.continuousAutoFocus) { d.focusMode = .continuousAutoFocus }
            } else if d.isLockingFocusWithCustomLensPositionSupported {
                d.setFocusModeLocked(lensPosition: m.lensPosition, completionHandler: nil)
            }
        }
    }

    // MARK: modes

    func setMode(_ mode: CaptureMode) {
        guard mode != state.mode, !state.recording, !state.timelapse.running else { return }
        cancelCountdown()
        state.mode = mode
        queue.async {
            self.session.beginConfiguration()
            if mode == .video {
                self.session.sessionPreset = .high
                self.addAudio()
            } else {
                self.session.sessionPreset = .photo
                if !self.cheeseListener.running { self.removeAudio() }
            }
            self.session.commitConfiguration()
            self.queue.async {
                self.session.beginConfiguration()
                self.setPhotoSize()
                self.session.commitConfiguration()
                if let r = self.rotation { self.applyRotation(r.videoRotationAngleForHorizonLevelCapture) }
                self.applyVideoChoices(video: mode == .video)
            }
        }
    }

    func addAudio() {
        guard audioInput == nil, let mic = AVCaptureDevice.default(for: .audio), let inp = try? AVCaptureDeviceInput(device: mic),
              session.canAddInput(inp) else { return }
        session.addInput(inp); audioInput = inp
        audioOutput.setSampleBufferDelegate(self, queue: frameQueue)
        if session.canAddOutput(audioOutput) { session.addOutput(audioOutput) }
    }

    func removeAudio() {
        if let a = audioInput { session.removeInput(a); audioInput = nil }
        if session.outputs.contains(audioOutput) { session.removeOutput(audioOutput) }
    }

    // MARK: shutter

    /// seconds nil = as the timer is set; a held shutter gives its own (3 s).
    func shutter(seconds: Int? = nil) {
        if state.countdown != nil { cancelCountdown(); return }
        if seriesRunning { return }
        let wait = seconds ?? state.timer
        switch state.mode {
        case .video:
            if state.recording { stopRecording() } else { afterTimer(wait) { self.startRecording() } }
        case .timelapse:
            if state.timelapse.running { stopTimelapse() } else { afterTimer(wait) { self.startTimelapse() } }
        case .photo:
            let kind = state.kind ?? .normal
            afterTimer(wait) {
                if kind.isSeries { self.takeSeries(kind) } else if self.state.burst { self.takeBurst() } else { self.takePhoto() }
            }
        }
    }

    func afterTimer(_ seconds: Int, _ go: @escaping () -> Void) {
        guard seconds > 0 else { go(); return }
        countdownTask = Task { @MainActor in
            for left in stride(from: seconds, to: 0, by: -1) {
                state.countdown = left; publish()
                if state.lightCue == true { blinkLight(times: left == 1 ? 2 : 1) }
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
            }
            state.countdown = nil; publish()
            go()
        }
    }

    func cancelCountdown() {
        countdownTask?.cancel(); countdownTask = nil
        if state.countdown != nil { state.countdown = nil; publish() }
    }

    func takeBurst() {
        for i in 0..<ShootRules.burstCount {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.12) { self.takePhoto(fast: true) }
        }
    }

    func takePhoto(fast: Bool = false) {
        let s = state
        let angle = captureAngle
        let shape = state.shape
        queue.async {
            guard self.configured else { return }
            let out = self.photoOutput
            var settings: AVCapturePhotoSettings
            if s.raw, !fast, let rawType = out.availableRawPhotoPixelFormatTypes.first(where: { AVCapturePhotoOutput.isAppleProRAWPixelFormat($0) })
                ?? out.availableRawPhotoPixelFormatTypes.first {
                let processed: [String: Any]? = out.availablePhotoCodecTypes.contains(.hevc) ? [AVVideoCodecKey: AVVideoCodecType.hevc] : nil
                settings = AVCapturePhotoSettings(rawPixelFormatType: rawType, processedFormat: processed)
            } else if out.availablePhotoCodecTypes.contains(.hevc) {
                settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc])
            } else {
                settings = AVCapturePhotoSettings()
            }
            if out.supportedFlashModes.contains(s.flash.av) && !fast { settings.flashMode = s.flash.av }
            settings.photoQualityPrioritization = fast ? .speed : .balanced
            if !fast { settings.maxPhotoDimensions = out.maxPhotoDimensions }
            if s.livePhoto, !fast, out.isLivePhotoCaptureEnabled {
                settings.livePhotoMovieFileURL = FileManager.default.temporaryDirectory.appendingPathComponent("live-\(UUID().uuidString).mov")
            }
            let blur = (s.kind ?? .normal) == .normal && !fast && !s.raw && !s.livePhoto ? s.blur : nil
            if blur != nil, out.isDepthDataDeliveryEnabled {
                settings.isDepthDataDeliveryEnabled = true
                settings.embedsDepthDataInPhoto = true
            }
            if let c = out.connection(with: .video), c.isVideoRotationAngleSupported(angle) { c.videoRotationAngle = angle }
            let p = PhotoProcessor(shape: shape, blur: blur, clicked: { [weak self] in
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.state.clicks = (self.state.clicks ?? 0) + 1
                    self.publish()
                }
            }) { [weak self] processor in self?.finished(processor) }
            self.processors[settings.uniqueID] = p
            out.capturePhoto(with: settings, delegate: p)
        }
    }

    func finished(_ p: PhotoProcessor) {
        queue.async { self.processors[p.id] = nil }
        guard let photo = p.photo else { return }
        if let b = p.blurNote { say(b) }
        p.saveToPhotos { [weak self] id in self?.remember(asset: id, as: p.fileName) }
        DispatchQueue.main.async {
            self.state.photosTaken += 1
            if self.state.timelapse.running { self.state.timelapse.taken += 1 }
            self.publish()
            self.server.line?.send(.photo, PhotoFile(name: p.fileName, data: photo).encoded())
        }
    }

    // MARK: 0.5 — series, light cue, hands-free, white from a tap

    /// HDR, focus stack or night: several shots, merged on the iPhone, saved as one photo.
    func takeSeries(_ kind: PhotoKind) {
        guard !seriesRunning, configured, let d = device else { return }
        seriesRunning = true
        let total = SeriesRules.count(kind)
        state.series = SeriesProgress(kind: kind, taken: 0, total: total)
        publish()
        let shape = state.shape, angle = captureAngle, manual = state.manual, bias = state.exposureBias
        let align = state.alignShots ?? true, waitStill = state.holdStill ?? false
        Task.detached { [weak self] in
            guard let self else { return }
            if waitStill { await self.waitUntilStill() }
            var shots: [CIImage] = []
            for i in 0..<total {
                await self.prepare(kind, step: i, device: d)
                if let img = await self.captureForSeries(angle: angle) { shots.append(img) }
                await MainActor.run { self.state.series?.taken = i + 1; self.publish() }
            }
            await self.restore(after: kind, manual: manual, bias: bias)
            await MainActor.run { self.state.series?.merging = true; self.publish() }
            let lined = align && shots.count > 1 ? Fuse.align(shots) : shots
            let merged = shots.count == total ? Fuse.merge(lined, kind: kind).flatMap(Fuse.heic) : nil
            let photo = merged.map { shape.crop($0) }
            await MainActor.run {
                self.seriesRunning = false
                self.state.series = nil
                self.publish()
                guard let photo else { self.say("The \(kind.title) photo could not be made — keep the iPhone still and try again"); return }
                let f = DateFormatter(); f.dateFormat = "yyyyMMdd-HHmmss"
                let name = "AMS-\(f.string(from: Date()))-\(kind.rawValue).heic"
                var id: String?
                PHPhotoLibrary.shared().performChanges({
                    let req = PHAssetCreationRequest.forAsset()
                    req.addResource(with: .photo, data: photo, options: nil)
                    id = req.placeholderForCreatedAsset?.localIdentifier
                }) { ok, _ in
                    if !ok { self.say("The photo could not be saved in Photos") }
                    if ok, let id { DispatchQueue.main.async { self.remember(asset: id, as: name) } }
                }
                self.state.photosTaken += 1
                self.publish()
                self.server.line?.send(.photo, PhotoFile(name: name, data: photo).encoded())
                self.say("\(kind.title) photo saved in the iPhone's Photos")
            }
        }
    }

    /// Sets the camera for shot `step` of the series, and waits until it is there.
    func prepare(_ kind: PhotoKind, step: Int, device d: AVCaptureDevice) async {
        await withCheckedContinuation { (go: CheckedContinuation<Void, Never>) in
            queue.async {
                guard (try? d.lockForConfiguration()) != nil else { go.resume(); return }
                switch kind {
                case .hdr:
                    let b = min(max(SeriesRules.hdrBiases[step], d.minExposureTargetBias), d.maxExposureTargetBias)
                    d.setExposureTargetBias(b) { _ in go.resume() }
                case .focusStack:
                    if step == 0, d.isExposureModeSupported(.locked) { d.exposureMode = .locked }
                    guard d.isLockingFocusWithCustomLensPositionSupported else { go.resume(); break }
                    if step == 0 { self.stackPlan = SeriesRules.stackPositions(center: d.lensPosition) }
                    let p = self.stackPlan[min(step, self.stackPlan.count - 1)]
                    d.setFocusModeLocked(lensPosition: p) { _ in go.resume() }
                case .night:
                    guard step == 0, d.isExposureModeSupported(.custom) else { go.resume(); break }
                    let f = d.activeFormat
                    let (t, iso) = SeriesRules.nightExposure(seconds: d.exposureDuration.seconds, iso: d.iso,
                                                             longest: f.maxExposureDuration.seconds, isoRange: f.minISO...f.maxISO)
                    d.setExposureModeCustom(duration: CMTime(seconds: t, preferredTimescale: 1_000_000), iso: iso) { _ in go.resume() }
                case .normal: go.resume()
                }
                d.unlockForConfiguration()
            }
        }
        // Let the picture settle after the change.
        try? await Task.sleep(for: .milliseconds(kind == .night && step > 0 ? 20 : 150))
    }

    @ObservationIgnored var stackPlan: [Float] = []

    func restore(after kind: PhotoKind, manual: ManualState, bias: Float) async {
        await MainActor.run {
            self.state.manual = manual
            self.applyExposure(); self.applyFocus()
            self.run(.exposureBias(bias))
        }
    }

    func captureForSeries(angle: CGFloat) async -> CIImage? {
        await withCheckedContinuation { (go: CheckedContinuation<CIImage?, Never>) in
            queue.async {
                let out = self.photoOutput
                let settings = out.availablePhotoCodecTypes.contains(.hevc)
                    ? AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc]) : AVCapturePhotoSettings()
                settings.flashMode = .off
                settings.photoQualityPrioritization = .speed
                if let c = out.connection(with: .video), c.isVideoRotationAngleSupported(angle) { c.videoRotationAngle = angle }
                let id = settings.uniqueID
                let shot = SeriesShot(clicked: { [weak self] in
                    DispatchQueue.main.async {
                        guard let self else { return }
                        self.state.clicks = (self.state.clicks ?? 0) + 1
                        self.publish()
                    }
                }) { [weak self] image in
                    self?.queue.async { self?.seriesShots[id] = nil }
                    go.resume(returning: image)
                }
                self.seriesShots[id] = shot
                out.capturePhoto(with: settings, delegate: shot)
            }
        }
    }

    /// The light (back torch) blinks: the "smile" cue during a countdown.
    func blinkLight(times: Int) {
        guard let d = device, d.hasTorch else { return }
        for i in 0..<times {
            let start = Double(i) * 0.3
            queue.asyncAfter(deadline: .now() + start) {
                guard (try? d.lockForConfiguration()) != nil else { return }
                try? d.setTorchModeOn(level: 0.6)
                d.unlockForConfiguration()
            }
            queue.asyncAfter(deadline: .now() + start + 0.12) {
                guard (try? d.lockForConfiguration()) != nil else { return }
                d.torchMode = .off
                d.unlockForConfiguration()
            }
        }
    }

    func setCheese(_ on: Bool) {
        guard on else {
            state.cheese = false
            cheeseListener.stop()
            if state.mode != .video { queue.async { self.session.beginConfiguration(); self.removeAudio(); self.session.commitConfiguration() } }
            return
        }
        CheeseListener.ask { [weak self] ok in
            guard let self else { return }
            self.state.cheeseAvailable = ok
            self.state.cheese = ok
            self.publish()
            guard ok else { self.say("Say cheese needs the microphone and speech OK: iPhone Settings › AMS Camera"); return }
            self.queue.async { self.session.beginConfiguration(); self.addAudio(); self.session.commitConfiguration() }
            self.cheeseListener.start()
        }
    }

    /// "Cheese" (0 s) or a raised hand (3 s): a photo, only in Photo mode and when nothing else runs.
    func handsFreeShot(seconds: Int) {
        guard state.mode == .photo, state.countdown == nil, !seriesRunning else { return }
        shutter(seconds: seconds)
        say(seconds == 0 ? "Heard \u{201C}cheese\u{201D}" : "Hand seen: photo in \(seconds) s")
    }

    func whiteFrom(x: Double, y: Double) {
        frameQueue.async {
            guard let px = self.lastPixels, let patch = WhitePatch.average(px, x: x, y: y) else { return }
            self.configureDevice { d in
                guard d.isLockingWhiteBalanceWithCustomDeviceGainsSupported else { return }
                let now = d.deviceWhiteBalanceGains
                guard let g = WhiteRules.gains(current: (now.redGain, now.greenGain, now.blueGain), patch: patch, maxGain: d.maxWhiteBalanceGain)
                else { self.say("Too dark there — tap something white or light grey"); return }
                let gains = AVCaptureDevice.WhiteBalanceGains(redGain: g.r, greenGain: g.g, blueGain: g.b)
                d.setWhiteBalanceModeLocked(with: gains, completionHandler: nil)
                let k = d.temperatureAndTintValues(for: gains).temperature
                self.update { $0.manual.whiteBalanceAuto = false; $0.manual.kelvin = min(max(k, ProRules.kelvinRange.lowerBound), ProRules.kelvinRange.upperBound) }
                self.say("White balance set from the tapped spot")
            }
        }
    }

    // MARK: time-lapse

    func startTimelapse() {
        state.timelapse.running = true
        state.timelapse.taken = 0
        publish()
        tickTimelapse(after: 0)
    }

    func tickTimelapse(after seconds: Int) {
        guard state.timelapse.running else { return }
        if seconds <= 0 {
            takePhoto(fast: false)
            state.timelapse.nextIn = Int(state.timelapse.interval)
        } else {
            state.timelapse.nextIn = seconds
        }
        publish()
        timelapseTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.tickTimelapse(after: (self.state.timelapse.nextIn ?? 1) - 1)
        }
    }

    func stopTimelapse() {
        timelapseTimer?.invalidate(); timelapseTimer = nil
        let n = state.timelapse.taken
        state.timelapse.running = false
        state.timelapse.nextIn = nil
        publish()
        say("Time-lapse stopped · \(n) photos in the iPhone's Photos")
    }

    // MARK: video

    func startRecording() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("video-\(UUID().uuidString).mov")
        queue.async {
            let slow = FrameRateRules.slowFactor(self.chosenFrameRate)
            guard let w = MovieWriter(url: url,
                                      video: self.videoOutput.recommendedVideoSettingsForAssetWriter(writingTo: .mov),
                                      audio: self.audioInput == nil || slow > 1 ? nil : self.audioOutput.recommendedAudioSettingsForAssetWriter(writingTo: .mov),
                                      slow: slow)
            else { self.say("The video could not start"); return }
            self.frameQueue.async { self.writer = w }
            DispatchQueue.main.async {
                self.state.recording = true
                self.state.recordingSeconds = 0
                self.publish()
                self.recordClock = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                    self?.state.recordingSeconds += 1; self?.publish()
                }
            }
        }
    }

    func stopRecording() {
        recordClock?.invalidate(); recordClock = nil
        let seconds = state.recordingSeconds
        state.recording = false
        publish()
        frameQueue.async {
            guard let w = self.writer else { return }
            self.writer = nil
            w.finish { url in
                guard let url else { self.say("The video could not be saved"); return }
                PHPhotoLibrary.shared().performChanges({
                    PHAssetCreationRequest.forAsset().addResource(with: .video, fileURL: url, options: nil)
                }) { ok, _ in
                    try? FileManager.default.removeItem(at: url)
                    self.say(ok ? "Video saved in the iPhone's Photos (\(ShootRules.clock(seconds)))" : "The video could not be saved in Photos")
                }
            }
        }
    }
}

// MARK: frames

extension CameraEngine: AVCaptureVideoDataOutputSampleBufferDelegate, AVCaptureAudioDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sample: CMSampleBuffer, from connection: AVCaptureConnection) {
        if output === audioOutput {
            if let writer { writer.append(audio: sample) } else { cheeseListener.append(sample) }
            return
        }
        writer?.append(video: sample)
        guard let pixels = CMSampleBufferGetImageBuffer(sample) else { return }
        frameCount += 1
        // Slow motion: the live picture and the checks still see about 30 frames a second.
        if previewEvery > 1 && frameCount % previewEvery != 0 { return }
        lastPixels = pixels
        if watchHands, frameCount % 6 == 3 { handWatcher.look(at: pixels) }
        look06(at: pixels)
        guard let line = server.line else { return }
        // Hot iPhone: every other frame only.
        if hot && frameCount % 2 == 1 { return }
        if line.pending > 4 { encoder.requestKeyFrame(); return }
        encoder.output = { [weak line] kind, data in line?.send(kind, data) }
        encoder.encode(pixels, time: CMSampleBufferGetPresentationTimeStamp(sample))
        let w = CVPixelBufferGetWidth(pixels), h = CVPixelBufferGetHeight(pixels)
        if frameCount % 30 == 0 {
            let aspect = Double(w) / Double(max(h, 1))
            DispatchQueue.main.async { if abs(self.state.aspect - aspect) > 0.01 { self.state.aspect = aspect; self.publish() } }
        }
        let set = overlays
        if set.any, frameCount % 6 == 0 {
            CVPixelBufferLockBaseAddress(pixels, .readOnly)
            defer { CVPixelBufferUnlockBaseAddress(pixels, .readOnly) }
            guard let base = CVPixelBufferGetBaseAddressOfPlane(pixels, 0) else { return }
            let (ow, oh) = Analysis.workSize(width: w, height: h)
            let gray = Analysis.downsample(luma: base.assumingMemoryBound(to: UInt8.self), width: w, height: h,
                                           bytesPerRow: CVPixelBufferGetBytesPerRowOfPlane(pixels, 0), toWidth: ow, toHeight: oh)
            line.send(.overlay, Analysis.compute(gray: gray, width: ow, height: oh, set: set).encoded())
        }
    }
}

extension FlashMode {
    var av: AVCaptureDevice.FlashMode {
        switch self { case .off: .off; case .auto: .auto; case .on: .on }
    }
}

/// Collects one capture: the photo, a RAW file and the Live Photo movie, then saves them as one item in Photos.
final class PhotoProcessor: NSObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    private(set) var id: Int64 = 0
    private(set) var photo: Data?
    private var raw: Data?
    private var liveURL: URL?
    private let done: (PhotoProcessor) -> Void
    private let clicked: () -> Void
    private let shape: AspectRatio
    private let blur: Double?
    /// Set when blur was asked for but could not be done.
    private(set) var blurNote: String?
    let fileName: String

    init(shape: AspectRatio, blur: Double? = nil, clicked: @escaping () -> Void, done: @escaping (PhotoProcessor) -> Void) {
        self.done = done
        self.clicked = clicked
        self.shape = shape
        self.blur = blur
        let f = DateFormatter(); f.dateFormat = "yyyyMMdd-HHmmss-SSS"
        fileName = "AMS-\(f.string(from: Date())).heic"
    }

    func photoOutput(_ output: AVCapturePhotoOutput, willBeginCaptureFor resolved: AVCaptureResolvedPhotoSettings) {
        id = resolved.uniqueID
    }

    /// The moment the picture is taken: the remote clicks and blinks (0.4).
    func photoOutput(_ output: AVCapturePhotoOutput, willCapturePhotoFor resolved: AVCaptureResolvedPhotoSettings) {
        clicked()
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard error == nil, let data = photo.fileDataRepresentation() else { return }
        // The normal copy is cut to the chosen shape; RAW stays the full picture.
        if photo.isRawPhoto { raw = data; return }
        var shot = data
        if let blur {
            if let b = BackgroundBlur.apply(data, strength: blur) { shot = b }
            else { blurNote = "No depth or person found — saved without blur" }
        }
        self.photo = shape.crop(shot)
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingLivePhotoToMovieFileAt url: URL, duration: CMTime,
                     photoDisplayTime: CMTime, resolvedSettings: AVCaptureResolvedPhotoSettings, error: Error?) {
        if error == nil { liveURL = url }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolved: AVCaptureResolvedPhotoSettings, error: Error?) {
        id = resolved.uniqueID
        if photo == nil, let raw { photo = raw }
        done(self)
    }

    func saveToPhotos(saved: @escaping (String) -> Void = { _ in }) {
        guard let photo else { return }
        let raw = self.raw, live = liveURL
        var id: String?
        PHPhotoLibrary.shared().performChanges({
            let req = PHAssetCreationRequest.forAsset()
            id = req.placeholderForCreatedAsset?.localIdentifier
            req.addResource(with: .photo, data: photo, options: nil)
            if let raw, raw != photo { req.addResource(with: .alternatePhoto, data: raw, options: nil) }
            if let live {
                let o = PHAssetResourceCreationOptions(); o.shouldMoveFile = true
                req.addResource(with: .pairedVideo, fileURL: live, options: o)
            }
        }) { ok, _ in if ok, let id { DispatchQueue.main.async { saved(id) } } }
    }
}

/// Writes a video from the camera frames (the same frames that feed the live picture).
final class MovieWriter: @unchecked Sendable {
    private let writer: AVAssetWriter
    private let videoIn: AVAssetWriterInput
    private let audioIn: AVAssetWriterInput?
    private var started = false
    private var start = CMTime.zero
    private let slow: Int
    let url: URL

    init?(url: URL, video: [String: Any]?, audio: [String: Any]?, slow: Int = 1) {
        self.slow = slow
        guard let w = try? AVAssetWriter(outputURL: url, fileType: .mov) else { return nil }
        self.url = url
        writer = w
        videoIn = AVAssetWriterInput(mediaType: .video, outputSettings: video)
        videoIn.expectsMediaDataInRealTime = true
        guard w.canAdd(videoIn) else { return nil }
        w.add(videoIn)
        if let audio {
            let a = AVAssetWriterInput(mediaType: .audio, outputSettings: audio)
            a.expectsMediaDataInRealTime = true
            if w.canAdd(a) { w.add(a); audioIn = a } else { audioIn = nil }
        } else { audioIn = nil }
    }

    func append(video sample: CMSampleBuffer) {
        if !started {
            guard writer.startWriting() else { return }
            start = CMSampleBufferGetPresentationTimeStamp(sample)
            writer.startSession(atSourceTime: start)
            started = true
        }
        guard videoIn.isReadyForMoreMediaData else { return }
        if slow > 1, let stretched = stretch(sample) { videoIn.append(stretched) } else { videoIn.append(sample) }
    }

    /// Slow motion: each frame's time is stretched from the start, so 240 frames a second play over 8 seconds.
    private func stretch(_ sample: CMSampleBuffer) -> CMSampleBuffer? {
        let pts = CMSampleBufferGetPresentationTimeStamp(sample)
        let newPTS = CMTimeAdd(start, CMTimeMultiply(CMTimeSubtract(pts, start), multiplier: Int32(slow)))
        var timing = CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: newPTS, decodeTimeStamp: .invalid)
        var out: CMSampleBuffer?
        CMSampleBufferCreateCopyWithNewTiming(allocator: nil, sampleBuffer: sample, sampleTimingEntryCount: 1,
                                              sampleTimingArray: &timing, sampleBufferOut: &out)
        return out
    }

    func append(audio sample: CMSampleBuffer) {
        guard started, let audioIn, audioIn.isReadyForMoreMediaData else { return }
        audioIn.append(sample)
    }

    func finish(_ done: @escaping (URL?) -> Void) {
        guard started else { done(nil); return }
        videoIn.markAsFinished(); audioIn?.markAsFinished()
        writer.finishWriting { [self] in done(writer.status == .completed ? url : nil) }
    }
}
#endif
