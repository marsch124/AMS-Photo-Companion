import AVFoundation
import CoreMedia
import PhotoCore
import SwiftUI
import VideoToolbox

#if os(iOS)
/// iPhone: turns camera frames into a small, quick H.264 stream (about 0.1 s of delay added).
final class VideoEncoder: @unchecked Sendable {
    /// Called with (kind, payload) for the line.
    var output: ((Wire.Kind, Data) -> Void)?
    private var session: VTCompressionSession?
    private var transfer: VTPixelTransferSession?
    private var pool: CVPixelBufferPool?
    private var size: (w: Int, h: Int) = (0, 0)
    private var lastSets: [Data] = []
    private var forceKey = true
    var longSide = 1280
    var bitrate = 4_000_000

    func requestKeyFrame() { forceKey = true }

    func reset() {
        if let s = session { VTCompressionSessionInvalidate(s) }
        session = nil; pool = nil; size = (0, 0); lastSets = []; forceKey = true
    }

    func encode(_ pixelBuffer: CVPixelBuffer, time: CMTime) {
        let (w, h) = Self.streamSize(width: CVPixelBufferGetWidth(pixelBuffer), height: CVPixelBufferGetHeight(pixelBuffer), longSide: longSide)
        if session == nil || size.w != w || size.h != h { make(width: w, height: h) }
        guard let session, let scaled = scale(pixelBuffer) else { return }
        var props: CFDictionary?
        if forceKey {
            props = [kVTEncodeFrameOptionKey_ForceKeyFrame: true] as CFDictionary
            forceKey = false
        }
        VTCompressionSessionEncodeFrame(session, imageBuffer: scaled, presentationTimeStamp: time, duration: .invalid,
                                        frameProperties: props, infoFlagsOut: nil) { [weak self] status, _, sample in
            guard status == noErr, let sample, let self else { return }
            self.deliver(sample)
        }
    }

    static func streamSize(width: Int, height: Int, longSide: Int) -> (Int, Int) {
        let (w, h) = Analysis.workSize(width: width, height: height, longSide: longSide)
        return (w & ~1, h & ~1)
    }

    private func make(width: Int, height: Int) {
        reset()
        size = (width, height)
        let spec = [kVTVideoEncoderSpecification_EnableLowLatencyRateControl: true] as CFDictionary
        var s: VTCompressionSession?
        VTCompressionSessionCreate(allocator: nil, width: Int32(width), height: Int32(height), codecType: kCMVideoCodecType_H264,
                                   encoderSpecification: spec, imageBufferAttributes: nil, compressedDataAllocator: nil,
                                   outputCallback: nil, refcon: nil, compressionSessionOut: &s)
        guard let s else { return }
        VTSessionSetProperty(s, key: kVTCompressionPropertyKey_RealTime, value: kCFBooleanTrue)
        VTSessionSetProperty(s, key: kVTCompressionPropertyKey_AllowFrameReordering, value: kCFBooleanFalse)
        VTSessionSetProperty(s, key: kVTCompressionPropertyKey_ProfileLevel, value: kVTProfileLevel_H264_High_AutoLevel)
        VTSessionSetProperty(s, key: kVTCompressionPropertyKey_AverageBitRate, value: bitrate as CFNumber)
        VTSessionSetProperty(s, key: kVTCompressionPropertyKey_MaxKeyFrameIntervalDuration, value: 2 as CFNumber)
        VTSessionSetProperty(s, key: kVTCompressionPropertyKey_ExpectedFrameRate, value: 30 as CFNumber)
        VTCompressionSessionPrepareToEncodeFrames(s)
        session = s
        var t: VTPixelTransferSession?
        VTPixelTransferSessionCreate(allocator: nil, pixelTransferSessionOut: &t)
        transfer = t
        let attrs: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
            kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height,
            kCVPixelBufferIOSurfacePropertiesKey as String: [:],
        ]
        var p: CVPixelBufferPool?
        CVPixelBufferPoolCreate(nil, nil, attrs as CFDictionary, &p)
        pool = p
    }

    private func scale(_ src: CVPixelBuffer) -> CVPixelBuffer? {
        guard let pool, let transfer else { return nil }
        var dst: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &dst)
        guard let dst, VTPixelTransferSessionTransferImage(transfer, from: src, to: dst) == noErr else { return nil }
        return dst
    }

    private func deliver(_ sample: CMSampleBuffer) {
        let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false) as? [[CFString: Any]]
        let key = !(attachments?.first?[kCMSampleAttachmentKey_NotSync] as? Bool ?? false)
        if key, let fmt = CMSampleBufferGetFormatDescription(sample) {
            var sets: [Data] = []
            var count = 0
            CMVideoFormatDescriptionGetH264ParameterSetAtIndex(fmt, parameterSetIndex: 0, parameterSetPointerOut: nil,
                                                               parameterSetSizeOut: nil, parameterSetCountOut: &count, nalUnitHeaderLengthOut: nil)
            for i in 0..<count {
                var ptr: UnsafePointer<UInt8>?
                var len = 0
                if CMVideoFormatDescriptionGetH264ParameterSetAtIndex(fmt, parameterSetIndex: i, parameterSetPointerOut: &ptr,
                                                                      parameterSetSizeOut: &len, parameterSetCountOut: nil,
                                                                      nalUnitHeaderLengthOut: nil) == noErr, let ptr {
                    sets.append(Data(bytes: ptr, count: len))
                }
            }
            if sets != lastSets || true {  // sent with every key frame, so a new remote can start at once
                lastSets = sets
                output?(.videoConfig, Wire.encodeParameterSets(sets))
            }
        }
        guard let block = CMSampleBufferGetDataBuffer(sample) else { return }
        var length = 0
        var ptr: UnsafeMutablePointer<CChar>?
        guard CMBlockBufferGetDataPointer(block, atOffset: 0, lengthAtOffsetOut: nil, totalLengthOut: &length, dataPointerOut: &ptr) == noErr,
              let ptr else { return }
        let data = Data(bytes: ptr, count: length)
        let micros = UInt64(max(0, CMSampleBufferGetPresentationTimeStamp(sample).seconds * 1_000_000))
        output?(.videoFrame, Wire.encodeVideoFrame(keyFrame: key, micros: micros, data: data))
    }
}
#endif

/// iPad/Mac: shows the stream. The display layer decodes H.264 itself.
@MainActor
final class StreamDisplay {
    let layer = AVSampleBufferDisplayLayer()
    private var format: CMVideoFormatDescription?
    private(set) var videoSize: CGSize = .zero
    var onSize: ((CGSize) -> Void)?
    var onNeedKeyFrame: (() -> Void)?
    private var waitingForKey = true

    init() { layer.videoGravity = .resizeAspect }

    func configure(_ payload: Data) {
        guard let sets = Wire.decodeParameterSets(payload), sets.count >= 2 else { return }
        var fmt: CMVideoFormatDescription?
        let status: OSStatus = sets[0].withUnsafeBytes { sps in
            sets[1].withUnsafeBytes { pps in
                let pointers = [sps.bindMemory(to: UInt8.self).baseAddress!, pps.bindMemory(to: UInt8.self).baseAddress!]
                let sizes = [sets[0].count, sets[1].count]
                return CMVideoFormatDescriptionCreateFromH264ParameterSets(allocator: nil, parameterSetCount: 2, parameterSetPointers: pointers,
                                                                           parameterSetSizes: sizes, nalUnitHeaderLength: 4, formatDescriptionOut: &fmt)
            }
        }
        guard status == noErr, let fmt else { return }
        let d = CMVideoFormatDescriptionGetDimensions(fmt)
        let size = CGSize(width: Int(d.width), height: Int(d.height))
        if format == nil || !CMFormatDescriptionEqual(format!, otherFormatDescription: fmt) {
            format = fmt
            if size != videoSize { videoSize = size; onSize?(size) }
        }
    }

    func show(_ payload: Data) {
        guard let frame = Wire.decodeVideoFrame(payload), let format else { return }
        if waitingForKey && !frame.keyFrame { return }
        waitingForKey = false
        var block: CMBlockBuffer?
        let bytes = Data(frame.data)
        guard CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: bytes.count, blockAllocator: nil,
                                                 customBlockSource: nil, offsetToData: 0, dataLength: bytes.count, flags: 0,
                                                 blockBufferOut: &block) == noErr, let block else { return }
        bytes.withUnsafeBytes { _ = CMBlockBufferReplaceDataBytes(with: $0.baseAddress!, blockBuffer: block, offsetIntoDestination: 0, dataLength: bytes.count) }
        var sample: CMSampleBuffer?
        var timing = CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: CMTime(value: CMTimeValue(frame.micros), timescale: 1_000_000),
                                        decodeTimeStamp: .invalid)
        var size = bytes.count
        guard CMSampleBufferCreateReady(allocator: nil, dataBuffer: block, formatDescription: format, sampleCount: 1, sampleTimingEntryCount: 1,
                                        sampleTimingArray: &timing, sampleSizeEntryCount: 1, sampleSizeArray: &size, sampleBufferOut: &sample) == noErr,
              let sample else { return }
        if let att = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: true), CFArrayGetCount(att) > 0 {
            let dict = unsafeBitCast(CFArrayGetValueAtIndex(att, 0), to: CFMutableDictionary.self)
            CFDictionarySetValue(dict, Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(),
                                 Unmanaged.passUnretained(kCFBooleanTrue).toOpaque())
        }
        let renderer = layer.sampleBufferRenderer
        if renderer.status == .failed {
            renderer.flush()
            waitingForKey = true
            onNeedKeyFrame?()
            return
        }
        renderer.enqueue(sample)
    }

    func clear() {
        layer.sampleBufferRenderer.flush(removingDisplayedImage: true, completionHandler: nil)
        waitingForKey = true
    }
}

#if os(iOS)
struct StreamView: UIViewRepresentable {
    let display: StreamDisplay
    func makeUIView(context: Context) -> LayerHost { LayerHost(display.layer) }
    func updateUIView(_ view: LayerHost, context: Context) {}

    final class LayerHost: UIView {
        let hosted: CALayer
        init(_ layer: CALayer) {
            hosted = layer
            super.init(frame: .zero)
            self.layer.addSublayer(layer)
            backgroundColor = .black
        }
        required init?(coder: NSCoder) { fatalError() }
        override func layoutSubviews() {
            super.layoutSubviews()
            CATransaction.begin(); CATransaction.setDisableActions(true)
            hosted.frame = bounds
            CATransaction.commit()
        }
    }
}
#else
struct StreamView: NSViewRepresentable {
    let display: StreamDisplay
    func makeNSView(context: Context) -> LayerHost { LayerHost(display.layer) }
    func updateNSView(_ view: LayerHost, context: Context) {}

    final class LayerHost: NSView {
        let hosted: CALayer
        init(_ layer: CALayer) {
            hosted = layer
            super.init(frame: .zero)
            wantsLayer = true
            self.layer?.backgroundColor = NSColor.black.cgColor
            self.layer?.addSublayer(layer)
        }
        required init?(coder: NSCoder) { fatalError() }
        override func layout() {
            super.layout()
            CATransaction.begin(); CATransaction.setDisableActions(true)
            hosted.frame = bounds
            CATransaction.commit()
        }
    }
}
#endif
