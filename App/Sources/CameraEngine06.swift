#if os(iOS)
import AVFoundation
import CoreImage
import CoreMotion
import Photos
import PhotoCore
import Vision

// MARK: 0.6 — hold still, movement shutter, follow focus, framing guide, frame rate, blur, bin
extension CameraEngine {
    func run06(_ command: Command) {
        switch command {
        case let .holdStill(on):
            state.holdStill = on
            state.steadiness = on ? (steadinessValue * 10).rounded() / 10 : nil
        case let .alignShots(on): state.alignShots = on
        case let .motionWatch(w):
            state.motionWatch = w.map { MotionWatch(box: $0.box.clamped, sensitivity: min(max($0.sensitivity, 1), 3)) }
            let set = state.motionWatch
            frameQueue.async { self.watch = set; self.previousGray = nil }
            if w != nil { say("Watching the box — movement takes the photo") }
        case let .track(x, y):
            state.tracking = Box(x: x - 0.09, y: y - 0.09, w: 0.18, h: 0.18).clamped
            frameQueue.async { self.follower.start(x: x, y: y) }
        case .stopTracking:
            state.tracking = nil
            frameQueue.async { self.follower.stop() }
        case let .framingGuide(on):
            state.framingGuide = on
            if !on { state.framing = nil }
            frameQueue.async { self.framingOn = on; self.framer.reset() }
        case let .frameRate(fps):
            let fps = (state.frameRates ?? [30]).contains(fps) ? fps : 30
            guard !state.recording else { break }
            state.frameRate = fps
            let video = state.mode == .video
            queue.async { self.chosenFrameRate = fps; if video { self.applyVideoChoices(video: true) } }
        case let .stabilize(on):
            guard !state.recording else { break }
            state.stabilize = on
            let video = state.mode == .video
            queue.async { self.stabilizeOn = on; if video { self.applyVideoChoices(video: true) } }
        case let .blur(v):
            state.blur = v.map { min(max($0, 0), 1) }
            if v != nil { state.kind = .normal; state.raw = false; state.livePhoto = false; state.burst = false }
            let on = v != nil
            queue.async {
                let out = self.photoOutput
                self.session.beginConfiguration()
                if out.isDepthDataDeliverySupported { out.isDepthDataDeliveryEnabled = on }
                self.session.commitConfiguration()
            }
        case let .binPhotos(names):
            binnedList = BinRules.adding(names, to: binnedList)
            state.binned = binnedList.count
        case .deleteBinned: deleteBinned()
        case .keepBinned:
            binnedList = []
            state.binned = 0
        default: break
        }
    }

    // MARK: hold still

    /// Every 0.1 s from the motion sensor (main queue).
    func motionTick(_ m: CMDeviceMotion) {
        let r = m.rotationRate
        let reading = StillRules.steadiness(rotationRate: (r.x * r.x + r.y * r.y + r.z * r.z).squareRoot())
        steadinessValue = StillRules.smoothed(previous: steadinessValue, reading: reading)
        guard state.holdStill == true else { return }
        let shown = (steadinessValue * 10).rounded() / 10
        if shown != state.steadiness { state.steadiness = shown; publish() }
    }

    /// Before a series: waits until the iPhone is still, at most `StillRules.longestWait` seconds.
    func waitUntilStill() async {
        let still = await MainActor.run { self.steadinessValue >= StillRules.stillEnough }
        guard !still else { return }
        await MainActor.run { self.state.waitingForStill = true; self.publish() }
        let end = Date().addingTimeInterval(StillRules.longestWait)
        while Date() < end {
            try? await Task.sleep(for: .milliseconds(100))
            if await MainActor.run(body: { self.steadinessValue >= StillRules.stillEnough }) { break }
        }
        await MainActor.run { self.state.waitingForStill = nil; self.publish() }
    }

    // MARK: video choices

    func frameRatesAvailable(_ d: AVCaptureDevice) -> [Int] {
        let best = d.formats.filter { Self.isVideoFormat($0) }
            .flatMap { $0.videoSupportedFrameRateRanges.map(\.maxFrameRate) }.max() ?? 30
        return FrameRateRules.available(maxRate: best)
    }

    private static func isVideoFormat(_ f: AVCaptureDevice.Format) -> Bool {
        let dims = CMVideoFormatDescriptionGetDimensions(f.formatDescription)
        let sub = CMFormatDescriptionGetMediaSubType(f.formatDescription)
        return dims.width == 1920 && dims.height == 1080
            && (sub == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange || sub == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange)
    }

    /// Camera queue. Video: the frame rate (a 1080p format that can do it) and stabilisation. Not video: back to normal.
    func applyVideoChoices(video: Bool) {
        let fps = video ? chosenFrameRate : 30
        frameQueue.async { self.previewEvery = FrameRateRules.previewEvery(fps) }
        guard video, let d = device else { return }
        let supports: (AVCaptureDevice.Format) -> Bool = { f in
            f.videoSupportedFrameRateRanges.contains { $0.minFrameRate <= Double(fps) && Double(fps) <= $0.maxFrameRate + 0.5 }
        }
        guard (try? d.lockForConfiguration()) != nil else { return }
        if !supports(d.activeFormat) || (fps > 30 && !Self.isVideoFormat(d.activeFormat)),
           let f = d.formats.first(where: { Self.isVideoFormat($0) && supports($0) }) {
            d.activeFormat = f
        }
        if supports(d.activeFormat) {
            let t = CMTime(value: 1, timescale: CMTimeScale(fps))
            d.activeVideoMinFrameDuration = t
            d.activeVideoMaxFrameDuration = t
        }
        d.unlockForConfiguration()
        if let c = videoOutput.connection(with: .video), c.isVideoStabilizationSupported {
            c.preferredVideoStabilizationMode = stabilizeOn ? .standard : .off
        }
        encoder.requestKeyFrame()
    }

    // MARK: per frame (frame queue)

    func look06(at pixels: CVPixelBuffer) {
        if let w = watch, frameCount % 6 == 1 { lookForMovement(pixels, w) }
        if follower.active, frameCount % 2 == 0 { follow(pixels) }
        if framingOn, frameCount % 15 == 7 { frame(pixels) }
    }

    private func lookForMovement(_ pixels: CVPixelBuffer, _ w: MotionWatch) {
        guard let (gray, gw, gh) = Self.gray(pixels) else { return }
        defer { previousGray = gray }
        guard let prev = previousGray, prev.count == gray.count, Date() >= movementPausedUntil else { return }
        guard MotionRules.moved(previous: prev, current: gray, width: gw, height: gh, box: w.box, sensitivity: w.sensitivity) else { return }
        movementPausedUntil = Date().addingTimeInterval(MotionRules.pause)
        DispatchQueue.main.async {
            guard self.state.mode == .photo, self.state.countdown == nil, !self.seriesRunning else { return }
            self.shutter(seconds: 0)
            self.say("Movement seen — photo taken")
        }
    }

    private func follow(_ pixels: CVPixelBuffer) {
        guard let box = follower.step(pixels) else {
            follower.stop()
            DispatchQueue.main.async { self.state.tracking = nil; self.publish(); self.say("Lost it — tap it again to follow") }
            return
        }
        DispatchQueue.main.async { if self.state.tracking != box { self.state.tracking = box; self.publish() } }
        guard frameCount % 6 == 0 else { return }
        let p = PointRules.sensorPoint(x: box.centerX, y: box.centerY, rotation: Double(captureAngle))
        let point = CGPoint(x: p.x, y: p.y)
        DispatchQueue.main.async {
            let manual = self.state.manual
            self.configureDevice { d in
                if manual.focusAuto, d.isFocusPointOfInterestSupported, d.isFocusModeSupported(.continuousAutoFocus) {
                    d.focusPointOfInterest = point; d.focusMode = .continuousAutoFocus
                }
                if manual.isoAuto && manual.shutterAuto, d.isExposurePointOfInterestSupported, d.isExposureModeSupported(.continuousAutoExposure) {
                    d.exposurePointOfInterest = point; d.exposureMode = .continuousAutoExposure
                }
            }
        }
    }

    private func frame(_ pixels: CVPixelBuffer) {
        guard let hint = framer.look(pixels) else { return }
        DispatchQueue.main.async { if self.state.framing != hint { self.state.framing = hint; self.publish() } }
    }

    /// A small grey copy of the frame (as the picture checks use).
    static func gray(_ pixels: CVPixelBuffer) -> ([UInt8], Int, Int)? {
        CVPixelBufferLockBaseAddress(pixels, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixels, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddressOfPlane(pixels, 0) else { return nil }
        let w = CVPixelBufferGetWidth(pixels), h = CVPixelBufferGetHeight(pixels)
        let (ow, oh) = Analysis.workSize(width: w, height: h)
        let gray = Analysis.downsample(luma: base.assumingMemoryBound(to: UInt8.self), width: w, height: h,
                                       bytesPerRow: CVPixelBufferGetBytesPerRowOfPlane(pixels, 0), toWidth: ow, toHeight: oh)
        return (gray, ow, oh)
    }

    // MARK: keep or bin

    /// File name → the photo in the iPhone's Photos, for the last 2000 photos.
    var assetIDs: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: "assetIDs") as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "assetIDs") }
    }
    var binnedList: [String] {
        get { UserDefaults.standard.stringArray(forKey: "binnedPhotos") ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: "binnedPhotos") }
    }

    func remember(asset id: String, as name: String) {
        var map = assetIDs
        map[name] = id
        if map.count > 2000 { for k in map.keys.sorted().prefix(map.count - 2000) { map[k] = nil } }
        assetIDs = map
    }

    func deleteBinned() {
        let names = binnedList
        let ids = names.compactMap { assetIDs[$0] }
        guard !ids.isEmpty else {
            binnedList = []; state.binned = 0; publish()
            say("Those photos are no longer on this iPhone")
            return
        }
        say("Confirm on the iPhone")
        PHPhotoLibrary.requestAuthorization(for: .readWrite) { status in
            guard status == .authorized || status == .limited else {
                self.say("Deleting needs full Photos access: iPhone Settings › AMS Camera › Photos")
                return
            }
            let assets = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
            PHPhotoLibrary.shared().performChanges({ PHAssetChangeRequest.deleteAssets(assets) }) { ok, _ in
                DispatchQueue.main.async {
                    if ok {
                        var map = self.assetIDs
                        for n in names { map[n] = nil }
                        self.assetIDs = map
                        self.binnedList = []
                        self.state.binned = 0
                        self.publish()
                        self.say(ids.count == 1 ? "1 photo deleted on the iPhone" : "\(ids.count) photos deleted on the iPhone")
                    } else {
                        self.say("Not deleted — the list stays")
                    }
                }
            }
        }
    }
}

/// Follow focus: Vision follows the tapped thing from frame to frame (frame queue only).
final class Follower: @unchecked Sendable {
    private let handler = VNSequenceRequestHandler()
    private var request: VNTrackObjectRequest?
    var active: Bool { request != nil }

    func start(x: Double, y: Double) {
        let size = 0.18
        let r = CGRect(x: min(max(x - size / 2, 0), 1 - size), y: min(max(1 - y - size / 2, 0), 1 - size), width: size, height: size)
        let req = VNTrackObjectRequest(detectedObjectObservation: VNDetectedObjectObservation(boundingBox: r))
        req.trackingLevel = .fast
        request = req
    }

    func stop() { request = nil }

    /// The box in the upright picture (top left 0…1); nil when it is lost.
    func step(_ pixels: CVPixelBuffer) -> Box? {
        guard let req = request else { return nil }
        guard (try? handler.perform([req], on: pixels, orientation: .up)) != nil,
              let obs = req.results?.first as? VNDetectedObjectObservation, obs.confidence >= 0.3 else { return nil }
        req.inputObservation = obs
        let b = obs.boundingBox
        return Box(x: b.minX, y: 1 - b.maxY, w: b.width, h: b.height)
    }
}

/// The framing guide: finds faces, works out the hint and says it out loud (frame queue only).
final class Framer: @unchecked Sendable {
    private let speech = AVSpeechSynthesizer()
    private var lastSeen: String?
    private var lastSpoken: String?
    private var spokenAt = Date.distantPast

    init() { speech.usesApplicationAudioSession = false }

    func reset() { lastSeen = nil; lastSpoken = nil }

    func look(_ pixels: CVPixelBuffer) -> FramingHint? {
        let req = VNDetectFaceRectanglesRequest()
        guard (try? VNImageRequestHandler(cvPixelBuffer: pixels, orientation: .up).perform([req])) != nil else { return nil }
        let faces = (req.results ?? []).map { o in
            Box(x: o.boundingBox.minX, y: 1 - o.boundingBox.maxY, w: o.boundingBox.width, h: o.boundingBox.height)
        }
        let hint = FramingRules.hint(faces: faces)
        // Say it when it was the same twice in a row (half a second), and not the same words again within 4 s.
        if hint.text == lastSeen, hint.people > 0,
           hint.text != lastSpoken || (!hint.allIn && Date().timeIntervalSince(spokenAt) > 4) {
            lastSpoken = hint.text
            spokenAt = Date()
            speech.speak(AVSpeechUtterance(string: hint.text))
        }
        lastSeen = hint.text
        return hint
    }
}

/// Background blur for one photo: with depth (dual camera) a lens-like blur, else a person outline; nil when neither.
enum BackgroundBlur {
    static func apply(_ data: Data, strength: Double) -> Data? {
        guard let image = CIImage(data: data, options: [.applyOrientationProperty: true]) else { return nil }
        let extent = image.extent
        var out: CIImage?
        if let disparity = CIImage(data: data, options: [.auxiliaryDisparity: true, .applyOrientationProperty: true]),
           let f = CIFilter(name: "CIDepthBlurEffect") {
            f.setValue(image, forKey: kCIInputImageKey)
            f.setValue(disparity, forKey: "inputDisparityImage")
            f.setValue(BlurRules.aperture(strength), forKey: "inputAperture")
            out = f.outputImage?.cropped(to: extent)
        }
        if out == nil, let mask = personMask(image) {
            let blurred = image.clampedToExtent()
                .applyingGaussianBlur(sigma: BlurRules.radius(strength, width: extent.width)).cropped(to: extent)
            out = image.applyingFilter("CIBlendWithMask", parameters: [kCIInputBackgroundImageKey: blurred, kCIInputMaskImageKey: mask])
        }
        guard let out else { return nil }
        // Keep the photo's details (time, place); the pixels are upright now.
        var props = image.properties
        props[kCGImagePropertyOrientation as String] = 1
        if var tiff = props[kCGImagePropertyTIFFDictionary as String] as? [String: Any] {
            tiff[kCGImagePropertyTIFFOrientation as String] = 1
            props[kCGImagePropertyTIFFDictionary as String] = tiff
        }
        return Fuse.heic(out.settingProperties(props))
    }

    /// A soft person outline the size of the picture; nil when nobody (or almost nobody) is in it.
    private static func personMask(_ image: CIImage) -> CIImage? {
        let req = VNGeneratePersonSegmentationRequest()
        req.qualityLevel = .accurate
        guard (try? VNImageRequestHandler(ciImage: image).perform([req])) != nil,
              let buf = req.results?.first?.pixelBuffer else { return nil }
        let m = CIImage(cvPixelBuffer: buf)
        let scaled = m.transformed(by: CGAffineTransform(scaleX: image.extent.width / m.extent.width,
                                                         y: image.extent.height / m.extent.height))
            .transformed(by: CGAffineTransform(translationX: image.extent.minX, y: image.extent.minY))
        // How much of the picture is person: too little = nobody there.
        let avg = scaled.applyingFilter("CIAreaAverage", parameters: [kCIInputExtentKey: CIVector(cgRect: image.extent)])
        var px = [Float](repeating: 0, count: 4)
        Fuse.context.render(avg, toBitmap: &px, rowBytes: 16, bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .RGBAf, colorSpace: nil)
        guard px[0] > 0.02 else { return nil }
        return scaled.clampedToExtent().applyingGaussianBlur(sigma: 2).cropped(to: image.extent)
    }
}

extension Fuse {
    /// Handheld: shifts each shot so it lines up with the first (worked out on small copies, so it is quick).
    static func align(_ shots: [CIImage]) -> [CIImage] {
        guard let first = shots.first else { return shots }
        let extent = first.extent
        let scale = min(1, 1024 / max(extent.width, extent.height))
        let small: (CIImage) -> CIImage = { $0.transformed(by: CGAffineTransform(scaleX: scale, y: scale)) }
        let reference = small(first)
        return [first] + shots.dropFirst().map { shot in
            let req = VNTranslationalImageRegistrationRequest(targetedCIImage: small(shot))
            guard (try? VNImageRequestHandler(ciImage: reference).perform([req])) != nil,
                  let t = (req.results?.first as? VNImageTranslationAlignmentObservation)?.alignmentTransform else { return shot }
            let move = CGAffineTransform(translationX: t.tx / scale, y: t.ty / scale)
            return shot.clampedToExtent().transformed(by: move).cropped(to: extent)
        }
    }
}
#endif
