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
    @ObservationIgnored private let queue = DispatchQueue(label: "amsphoto.camera")
    @ObservationIgnored private let frameQueue = DispatchQueue(label: "amsphoto.frames")
    @ObservationIgnored private var device: AVCaptureDevice?
    @ObservationIgnored private var input: AVCaptureDeviceInput?
    @ObservationIgnored private let photoOutput = AVCapturePhotoOutput()
    @ObservationIgnored private let videoOutput = AVCaptureVideoDataOutput()
    @ObservationIgnored private let audioOutput = AVCaptureAudioDataOutput()
    @ObservationIgnored private var audioInput: AVCaptureDeviceInput?
    @ObservationIgnored private let encoder = VideoEncoder()
    @ObservationIgnored private var rotation: AVCaptureDevice.RotationCoordinator?
    @ObservationIgnored private var rotationWatch: NSKeyValueObservation?
    @ObservationIgnored private var captureAngle: CGFloat = 90
    @ObservationIgnored private var zoomMultiplier: Double = 1
    @ObservationIgnored private var overlays = OverlaySet()
    @ObservationIgnored private var frameCount = 0
    @ObservationIgnored private var processors: [Int64: PhotoProcessor] = [:]
    @ObservationIgnored private let motion = CMMotionManager()
    @ObservationIgnored private var countdownTask: Task<Void, Never>?
    @ObservationIgnored private var timelapseTimer: Timer?
    @ObservationIgnored private var recordClock: Timer?
    @ObservationIgnored private var writer: MovieWriter?
    @ObservationIgnored private var configured = false
    @ObservationIgnored private var lastSent: CameraState?
    @ObservationIgnored private var hot = false

    var captureDevice: AVCaptureDevice? { device }

    // MARK: start

    func start() {
        UIApplication.shared.isIdleTimerDisabled = true
        UIDevice.current.isBatteryMonitoringEnabled = true
        server.onConnected = { [weak self] on in self?.linkChanged(on) }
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

    private func configure() {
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
        }
    }

    private func setPhotoSize() {
        guard let dev = device else { return }
        if let biggest = dev.activeFormat.supportedMaxPhotoDimensions.max(by: { $0.width * $0.height < $1.width * $1.height }) {
            photoOutput.maxPhotoDimensions = biggest
        }
        photoOutput.isLivePhotoCaptureEnabled = photoOutput.isLivePhotoCaptureSupported
        if photoOutput.isAppleProRAWSupported { photoOutput.isAppleProRAWEnabled = true }
    }

    private func applyRotation(_ angle: CGFloat) {
        guard writer == nil else { return }  // never turn the picture while a video records
        captureAngle = angle
        if let c = videoOutput.connection(with: .video), c.isVideoRotationAngleSupported(angle) { c.videoRotationAngle = angle }
        encoder.requestKeyFrame()
    }

    // MARK: device watch (battery, heat, level)

    private func watchDevice() {
        let nc = NotificationCenter.default
        nc.addObserver(forName: UIDevice.batteryLevelDidChangeNotification, object: nil, queue: .main) { [weak self] _ in self?.readDevice() }
        nc.addObserver(forName: UIDevice.batteryStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in self?.readDevice() }
        nc.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in self?.readDevice() }
        readDevice()
        if motion.isDeviceMotionAvailable {
            motion.deviceMotionUpdateInterval = 0.1
            motion.startDeviceMotionUpdates(to: .main) { [weak self] m, _ in
                guard let self, let g = m?.gravity else { return }
                let t = LevelRules.tilt(gravityX: g.x, gravityY: g.y).map { ($0 * 10).rounded() / 10 }
                if t != self.state.tilt { self.state.tilt = t; self.publish() }
            }
        }
    }

    private func readDevice() {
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

    private func linkChanged(_ on: Bool) {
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

    private func received(_ kind: Wire.Kind, _ data: Data) {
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

    private func update(_ change: @escaping (inout CameraState) -> Void) {
        DispatchQueue.main.async { change(&self.state); self.publish() }
    }

    private func say(_ text: String) {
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
        case let .burst(on): state.burst = on; if on { state.livePhoto = false }; publish()
        case let .livePhoto(on): state.livePhoto = on && state.livePhotoAvailable; if on { state.burst = false }; publish()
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
        case .photoKind, .lightCue, .cheese, .raiseHand, .whiteAt: break  // 0.5: filled in below
        }
        publish()
    }

    private func configureDevice(_ work: @escaping (AVCaptureDevice) -> Void) {
        queue.async {
            guard let d = self.device, (try? d.lockForConfiguration()) != nil else { return }
            work(d)
            d.unlockForConfiguration()
        }
    }

    private func setZoom(_ display: Double) {
        let z = LensRules.clamp(display, min: state.minZoom, max: state.maxZoom)
        state.zoom = z
        let m = zoomMultiplier
        configureDevice { d in
            let f = CGFloat(LensRules.deviceZoom(display: z, multiplier: m))
            d.videoZoomFactor = min(max(f, d.minAvailableVideoZoomFactor), d.maxAvailableVideoZoomFactor)
        }
    }

    private func focus(x: Double, y: Double) {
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

    private func lock(_ on: Bool) {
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

    private func applyExposure() {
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

    private func applyWhiteBalance() {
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

    private func applyFocus() {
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

    private func setMode(_ mode: CaptureMode) {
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
                self.removeAudio()
            }
            self.session.commitConfiguration()
            self.queue.async {
                self.session.beginConfiguration()
                self.setPhotoSize()
                self.session.commitConfiguration()
                if let r = self.rotation { self.applyRotation(r.videoRotationAngleForHorizonLevelCapture) }
            }
        }
    }

    private func addAudio() {
        guard audioInput == nil, let mic = AVCaptureDevice.default(for: .audio), let inp = try? AVCaptureDeviceInput(device: mic),
              session.canAddInput(inp) else { return }
        session.addInput(inp); audioInput = inp
        audioOutput.setSampleBufferDelegate(self, queue: frameQueue)
        if session.canAddOutput(audioOutput) { session.addOutput(audioOutput) }
    }

    private func removeAudio() {
        if let a = audioInput { session.removeInput(a); audioInput = nil }
        if session.outputs.contains(audioOutput) { session.removeOutput(audioOutput) }
    }

    // MARK: shutter

    /// seconds nil = as the timer is set; a held shutter gives its own (3 s).
    func shutter(seconds: Int? = nil) {
        if state.countdown != nil { cancelCountdown(); return }
        let wait = seconds ?? state.timer
        switch state.mode {
        case .video:
            if state.recording { stopRecording() } else { afterTimer(wait) { self.startRecording() } }
        case .timelapse:
            if state.timelapse.running { stopTimelapse() } else { afterTimer(wait) { self.startTimelapse() } }
        case .photo:
            afterTimer(wait) { self.state.burst ? self.takeBurst() : self.takePhoto() }
        }
    }

    private func afterTimer(_ seconds: Int, _ go: @escaping () -> Void) {
        guard seconds > 0 else { go(); return }
        countdownTask = Task { @MainActor in
            for left in stride(from: seconds, to: 0, by: -1) {
                state.countdown = left; publish()
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
            }
            state.countdown = nil; publish()
            go()
        }
    }

    private func cancelCountdown() {
        countdownTask?.cancel(); countdownTask = nil
        if state.countdown != nil { state.countdown = nil; publish() }
    }

    private func takeBurst() {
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
            if let c = out.connection(with: .video), c.isVideoRotationAngleSupported(angle) { c.videoRotationAngle = angle }
            let p = PhotoProcessor(shape: shape, clicked: { [weak self] in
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

    private func finished(_ p: PhotoProcessor) {
        queue.async { self.processors[p.id] = nil }
        guard let photo = p.photo else { return }
        p.saveToPhotos()
        DispatchQueue.main.async {
            self.state.photosTaken += 1
            if self.state.timelapse.running { self.state.timelapse.taken += 1 }
            self.publish()
            self.server.line?.send(.photo, PhotoFile(name: p.fileName, data: photo).encoded())
        }
    }

    // MARK: time-lapse

    private func startTimelapse() {
        state.timelapse.running = true
        state.timelapse.taken = 0
        publish()
        tickTimelapse(after: 0)
    }

    private func tickTimelapse(after seconds: Int) {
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

    private func stopTimelapse() {
        timelapseTimer?.invalidate(); timelapseTimer = nil
        let n = state.timelapse.taken
        state.timelapse.running = false
        state.timelapse.nextIn = nil
        publish()
        say("Time-lapse stopped · \(n) photos in the iPhone's Photos")
    }

    // MARK: video

    private func startRecording() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("video-\(UUID().uuidString).mov")
        queue.async {
            guard let w = MovieWriter(url: url,
                                      video: self.videoOutput.recommendedVideoSettingsForAssetWriter(writingTo: .mov),
                                      audio: self.audioInput == nil ? nil : self.audioOutput.recommendedAudioSettingsForAssetWriter(writingTo: .mov))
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

    private func stopRecording() {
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
        if output === audioOutput { writer?.append(audio: sample); return }
        writer?.append(video: sample)
        guard let pixels = CMSampleBufferGetImageBuffer(sample) else { return }
        frameCount += 1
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
    let fileName: String

    init(shape: AspectRatio, clicked: @escaping () -> Void, done: @escaping (PhotoProcessor) -> Void) {
        self.done = done
        self.clicked = clicked
        self.shape = shape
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
        if photo.isRawPhoto { raw = data } else { self.photo = shape.crop(data) }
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

    func saveToPhotos() {
        guard let photo else { return }
        let raw = self.raw, live = liveURL
        PHPhotoLibrary.shared().performChanges({
            let req = PHAssetCreationRequest.forAsset()
            req.addResource(with: .photo, data: photo, options: nil)
            if let raw, raw != photo { req.addResource(with: .alternatePhoto, data: raw, options: nil) }
            if let live {
                let o = PHAssetResourceCreationOptions(); o.shouldMoveFile = true
                req.addResource(with: .pairedVideo, fileURL: live, options: o)
            }
        }, completionHandler: nil)
    }
}

/// Writes a video from the camera frames (the same frames that feed the live picture).
final class MovieWriter: @unchecked Sendable {
    private let writer: AVAssetWriter
    private let videoIn: AVAssetWriterInput
    private let audioIn: AVAssetWriterInput?
    private var started = false
    let url: URL

    init?(url: URL, video: [String: Any]?, audio: [String: Any]?) {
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
            writer.startSession(atSourceTime: CMSampleBufferGetPresentationTimeStamp(sample))
            started = true
        }
        if videoIn.isReadyForMoreMediaData { videoIn.append(sample) }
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
