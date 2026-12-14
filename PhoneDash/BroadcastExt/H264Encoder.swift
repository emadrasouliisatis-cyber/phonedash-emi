import Foundation
import VideoToolbox
import CoreMedia

/// Hardware H.264 encoder (low latency, no B-frames).
final class H264Encoder {
    /// Called with SPS and PPS before every key frame.
    var onFormat: ((Data, Data) -> Void)?
    /// Called with AVCC data (4-byte length prefixed NAL units), key frame flag and orientation.
    var onFrame: ((Data, Bool, UInt8) -> Void)?

    private var session: VTCompressionSession?
    private var forceKey = true
    private let lock = NSLock()

    init?(width: Int32, height: Int32) {
        var created: VTCompressionSession?
        let status = VTCompressionSessionCreate(
            allocator: kCFAllocatorDefault,
            width: width,
            height: height,
            codecType: kCMVideoCodecType_H264,
            encoderSpecification: nil,
            imageBufferAttributes: nil,
            compressedDataAllocator: nil,
            outputCallback: nil,
            refcon: nil,
            compressionSessionOut: &created)
        guard status == noErr, let s = created else { return nil }

        VTSessionSetProperty(s, key: kVTCompressionPropertyKey_RealTime, value: kCFBooleanTrue)
        VTSessionSetProperty(s, key: kVTCompressionPropertyKey_ProfileLevel, value: kVTProfileLevel_H264_Main_AutoLevel)
        VTSessionSetProperty(s, key: kVTCompressionPropertyKey_AllowFrameReordering, value: kCFBooleanFalse)
        VTSessionSetProperty(s, key: kVTCompressionPropertyKey_AverageBitRate, value: NSNumber(value: 3_000_000))
        VTSessionSetProperty(s, key: kVTCompressionPropertyKey_MaxKeyFrameInterval, value: NSNumber(value: 60))
        VTSessionSetProperty(s, key: kVTCompressionPropertyKey_ExpectedFrameRate, value: NSNumber(value: 30))
        VTCompressionSessionPrepareToEncodeFrames(s)
        session = s
    }

    func requestKeyFrame() {
        lock.lock()
        forceKey = true
        lock.unlock()
    }

    func encode(_ pixelBuffer: CVPixelBuffer, pts: CMTime, orientation: UInt8) {
        guard let s = session else { return }
        lock.lock()
        let key = forceKey
        forceKey = false
        lock.unlock()

        let props: CFDictionary? = key ? ([kVTEncodeFrameOptionKey_ForceKeyFrame as String: true] as CFDictionary) : nil
        VTCompressionSessionEncodeFrame(s, imageBuffer: pixelBuffer, presentationTimeStamp: pts,
                                        duration: .invalid, frameProperties: props,
                                        infoFlagsOut: nil) { [weak self] status, _, sample in
            guard status == noErr, let sample = sample else { return }
            self?.output(sample, orientation: orientation)
        }
    }

    private func output(_ sample: CMSampleBuffer, orientation: UInt8) {
        var isKey = true
        if let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false),
           CFArrayGetCount(attachments) > 0 {
            let dict = unsafeBitCast(CFArrayGetValueAtIndex(attachments, 0), to: CFDictionary.self) as NSDictionary
            if let notSync = dict[kCMSampleAttachmentKey_NotSync as String] as? Bool, notSync {
                isKey = false
            }
        }

        if isKey, let fmt = CMSampleBufferGetFormatDescription(sample),
           let sps = parameterSet(fmt, 0), let pps = parameterSet(fmt, 1) {
            onFormat?(sps, pps)
        }

        guard let block = CMSampleBufferGetDataBuffer(sample) else { return }
        let length = CMBlockBufferGetDataLength(block)
        var data = Data(count: length)
        let status = data.withUnsafeMutableBytes { (raw: UnsafeMutableRawBufferPointer) -> OSStatus in
            guard let base = raw.baseAddress else { return -1 }
            return CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: length, destination: base)
        }
        guard status == kCMBlockBufferNoErr else { return }
        onFrame?(data, isKey, orientation)
    }

    private func parameterSet(_ fmt: CMFormatDescription, _ index: Int) -> Data? {
        var pointer: UnsafePointer<UInt8>?
        var size = 0
        let status = CMVideoFormatDescriptionGetH264ParameterSetAtIndex(
            fmt,
            parameterSetIndex: index,
            parameterSetPointerOut: &pointer,
            parameterSetSizeOut: &size,
            parameterSetCountOut: nil,
            nalUnitHeaderLengthOut: nil)
        guard status == noErr, let p = pointer else { return nil }
        return Data(bytes: p, count: size)
    }

    func invalidate() {
        if let s = session {
            VTCompressionSessionCompleteFrames(s, untilPresentationTimeStamp: .invalid)
            VTCompressionSessionInvalidate(s)
        }
        session = nil
    }
}
