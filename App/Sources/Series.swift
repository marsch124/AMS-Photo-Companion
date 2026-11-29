#if os(iOS)
import AVFoundation
import CoreImage
import Speech
import Vision
import PhotoCore

// MARK: one shot of a series (HDR, focus stack, night)

/// Takes one photo and hands back the picture, upright. Clicks the remotes at the moment it is taken.
final class SeriesShot: NSObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    private var data: Data?
    private let clicked: () -> Void
    private var done: ((CIImage?) -> Void)?

    init(clicked: @escaping () -> Void, done: @escaping (CIImage?) -> Void) {
        self.clicked = clicked
        self.done = done
    }

    func photoOutput(_ output: AVCapturePhotoOutput, willCapturePhotoFor resolved: AVCaptureResolvedPhotoSettings) { clicked() }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if error == nil { data = photo.fileDataRepresentation() }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolved: AVCaptureResolvedPhotoSettings, error: Error?) {
        let image = data.flatMap { CIImage(data: $0, options: [.applyOrientationProperty: true]) }
        done?(image); done = nil
    }
}

// MARK: merging

/// Merges a series into one picture on the iPhone's graphics chip (Core Image).
/// HDR = exposure fusion (each pixel from the shots where it is best exposed), focus stack = each pixel from the
/// sharpest shot, night = the average (noise drops by the square root of the number of shots).
enum Fuse {
    static let context = CIContext(options: [.workingFormat: CIFormat.RGBAh, .cacheIntermediates: false])

    // Deprecated by Apple in favour of Metal kernels, still supported; tiny, so kept as text.
    private static let accumulate = CIColorKernel(source: """
        kernel vec4 acc(__sample sum, __sample img, __sample w) { return vec4(sum.rgb + img.rgb * w.r, 1.0); }
        """)!
    private static let addWeight = CIColorKernel(source: """
        kernel vec4 addw(__sample sum, __sample w) { return vec4(sum.r + w.r, sum.r + w.r, sum.r + w.r, 1.0); }
        """)!
    private static let finish = CIColorKernel(source: """
        kernel vec4 fin(__sample num, __sample den) { return vec4(num.rgb / max(den.r, 0.00001), 1.0); }
        """)!
    private static let exposureKernel = CIColorKernel(source: """
        kernel vec4 ew(__sample c) {
            float l = sqrt(max(dot(c.rgb, vec3(0.2126, 0.7152, 0.0722)), 0.0));
            float w = exp(-((l - 0.5) * (l - 0.5)) / 0.08) + 0.0001;
            return vec4(w, w, w, 1.0);
        }
        """)!
    private static let energyKernel = CIColorKernel(source: """
        kernel vec4 en(__sample c) {
            float v = abs(c.r) + abs(c.g) + abs(c.b);
            v = v * v;
            return vec4(v, v, v, 1.0);
        }
        """)!
    private static let powerKernel = CIColorKernel(source: """
        kernel vec4 pw(__sample c) { float v = c.r * c.r + 0.0000001; return vec4(v, v, v, 1.0); }
        """)!

    static func merge(_ images: [CIImage], kind: PhotoKind) -> CIImage? {
        guard let first = images.first else { return nil }
        let extent = first.extent
        let shots = images.map { $0.cropped(to: extent) }
        if shots.count == 1 { return first }
        let weights: [CIImage]
        switch kind {
        case .night, .normal:
            weights = shots.map { _ in CIImage(color: CIColor(red: 1, green: 1, blue: 1)).cropped(to: extent) }
        case .hdr:
            weights = shots.map { blur(exposureKernel.apply(extent: extent, arguments: [$0]) ?? $0, radius: 4, extent: extent) }
        case .focusStack:
            weights = shots.map { img in
                let lap = img.clampedToExtent().applyingFilter("CIConvolution3X3", parameters: [
                    "inputWeights": CIVector(values: [0, -1, 0, -1, 4, -1, 0, -1, 0], count: 9), "inputBias": 0,
                ]).cropped(to: extent)
                let energy = energyKernel.apply(extent: extent, arguments: [lap]) ?? lap
                let soft = blur(energy, radius: 8, extent: extent)
                return powerKernel.apply(extent: extent, arguments: [soft]) ?? soft
            }
        }
        var num = CIImage(color: CIColor(red: 0, green: 0, blue: 0)).cropped(to: extent)
        var den = num
        for (img, w) in zip(shots, weights) {
            num = accumulate.apply(extent: extent, arguments: [num, img, w]) ?? num
            den = addWeight.apply(extent: extent, arguments: [den, w]) ?? den
        }
        return finish.apply(extent: extent, arguments: [num, den])
    }

    private static func blur(_ img: CIImage, radius: Double, extent: CGRect) -> CIImage {
        img.clampedToExtent().applyingGaussianBlur(sigma: radius).cropped(to: extent)
    }

    /// The merged picture as HEIC (Display P3), ready for Photos.
    static func heic(_ image: CIImage) -> Data? {
        let space = CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpaceCreateDeviceRGB()
        return context.heifRepresentation(of: image, format: .RGBA8, colorSpace: space, options: [:])
    }
}

// MARK: "cheese"

/// Listens on the iPhone (speech recognised on the iPhone itself when it can) and calls `heard` on "cheese".
/// The sound comes from the camera's own microphone feed, so it never fights the camera for the microphone.
final class CheeseListener: @unchecked Sendable {
    var heard: (() -> Void)?
    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var startedAt = Date()
    private var quietUntil = Date.distantPast
    private let lock = NSLock()
    private(set) var running = false

    /// Asks for the microphone and speech OK. Calls back on the main queue.
    static func ask(_ done: @escaping (Bool) -> Void) {
        AVCaptureDevice.requestAccess(for: .audio) { mic in
            guard mic else { DispatchQueue.main.async { done(false) }; return }
            SFSpeechRecognizer.requestAuthorization { s in DispatchQueue.main.async { done(s == .authorized) } }
        }
    }

    func start() {
        lock.lock(); defer { lock.unlock() }
        running = true
        begin()
    }

    func stop() {
        lock.lock(); defer { lock.unlock() }
        running = false
        end()
    }

    /// Fed from the camera's audio output (frame queue).
    func append(_ sample: CMSampleBuffer) {
        lock.lock(); defer { lock.unlock() }
        guard running else { return }
        // Apple ends a recognition after about a minute: start a fresh one before that.
        if Date().timeIntervalSince(startedAt) > 50 { end(); begin() }
        request?.appendAudioSampleBuffer(sample)
    }

    private func begin() {
        guard let r = recognizer, r.isAvailable else { return }
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        if r.supportsOnDeviceRecognition { req.requiresOnDeviceRecognition = true }
        req.taskHint = .search
        request = req
        startedAt = Date()
        task = r.recognitionTask(with: req) { [weak self] result, error in
            guard let self else { return }
            if let text = result?.bestTranscription.formattedString, CheeseRules.heard(text) {
                self.lock.lock()
                let now = Date()
                let fire = now >= self.quietUntil
                if fire { self.quietUntil = now.addingTimeInterval(CheeseRules.pause) }
                // A fresh recognition, so the same "cheese" is not heard again.
                self.end(); if self.running { self.begin() }
                self.lock.unlock()
                if fire { DispatchQueue.main.async { self.heard?() } }
            } else if error != nil || result?.isFinal == true {
                self.lock.lock()
                self.end(); if self.running { self.begin() }
                self.lock.unlock()
            }
        }
    }

    private func end() {
        request?.endAudio(); request = nil
        task?.cancel(); task = nil
    }
}

// MARK: raised hand

/// Looks for an open hand held up (about five times a second, on the frame queue).
final class HandWatcher: @unchecked Sendable {
    var seen: (() -> Void)?
    private var inARow = 0
    private var quietUntil = Date.distantPast
    private let request: VNDetectHumanHandPoseRequest = {
        let r = VNDetectHumanHandPoseRequest()
        r.maximumHandCount = 2
        return r
    }()

    func look(at pixels: CVPixelBuffer) {
        guard Date() >= quietUntil else { return }
        let handler = VNImageRequestHandler(cvPixelBuffer: pixels, orientation: .up)
        try? handler.perform([request])
        let open = (request.results ?? []).contains { HandWatcher.isOpen($0) }
        inARow = open ? inARow + 1 : 0
        if inARow >= HandRules.seenInARow {
            inARow = 0
            quietUntil = Date().addingTimeInterval(HandRules.pause)
            DispatchQueue.main.async { self.seen?() }
        }
    }

    private static func isOpen(_ hand: VNHumanHandPoseObservation) -> Bool {
        guard let wrist = try? hand.recognizedPoint(.wrist), wrist.confidence > 0.3 else { return false }
        let pairs: [(VNHumanHandPoseObservation.JointName, VNHumanHandPoseObservation.JointName)] =
            [(.indexMCP, .indexTip), (.middleMCP, .middleTip), (.ringMCP, .ringTip), (.littleMCP, .littleTip)]
        let fingers = pairs.compactMap { k, t -> (knuckle: HandRules.Point, tip: HandRules.Point)? in
            guard let a = try? hand.recognizedPoint(k), let b = try? hand.recognizedPoint(t), a.confidence > 0.3, b.confidence > 0.3 else { return nil }
            return (HandRules.Point(a.location.x, a.location.y), HandRules.Point(b.location.x, b.location.y))
        }
        return HandRules.isRaisedOpenHand(wrist: HandRules.Point(wrist.location.x, wrist.location.y), fingers: fingers)
    }
}

// MARK: white from a tap

enum WhitePatch {
    /// The average colour (linear, 0…1) of a small square around (x, y) of an upright 4:2:0 full-range picture.
    static func average(_ pixels: CVPixelBuffer, x: Double, y: Double) -> (r: Float, g: Float, b: Float)? {
        CVPixelBufferLockBaseAddress(pixels, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixels, .readOnly) }
        guard CVPixelBufferGetPlaneCount(pixels) >= 2,
              let yBase = CVPixelBufferGetBaseAddressOfPlane(pixels, 0)?.assumingMemoryBound(to: UInt8.self),
              let cBase = CVPixelBufferGetBaseAddressOfPlane(pixels, 1)?.assumingMemoryBound(to: UInt8.self) else { return nil }
        let w = CVPixelBufferGetWidth(pixels), h = CVPixelBufferGetHeight(pixels)
        let yRow = CVPixelBufferGetBytesPerRowOfPlane(pixels, 0), cRow = CVPixelBufferGetBytesPerRowOfPlane(pixels, 1)
        let cx = Int(x * Double(w)), cy = Int(y * Double(h)), half = max(w / 60, 4)
        var sr: Float = 0, sg: Float = 0, sb: Float = 0, n: Float = 0
        for py in stride(from: max(cy - half, 0), to: min(cy + half, h), by: 2) {
            for px in stride(from: max(cx - half, 0), to: min(cx + half, w), by: 2) {
                let Y = Float(yBase[py * yRow + px]) / 255
                let ci = (py / 2) * cRow + (px / 2) * 2
                let cb = Float(cBase[ci]) / 255 - 0.5, cr = Float(cBase[ci + 1]) / 255 - 0.5
                let r = Y + 1.402 * cr, g = Y - 0.344 * cb - 0.714 * cr, b = Y + 1.772 * cb
                sr += pow(max(r, 0), 2.2); sg += pow(max(g, 0), 2.2); sb += pow(max(b, 0), 2.2); n += 1
            }
        }
        guard n > 0 else { return nil }
        return (sr / n, sg / n, sb / n)
    }
}
#endif
