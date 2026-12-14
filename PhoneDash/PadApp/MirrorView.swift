import UIKit
import AVFoundation
import CoreMedia

/// A view whose backing layer is an AVSampleBufferDisplayLayer.
final class DisplayView: UIView {
    override class var layerClass: AnyClass {
        return AVSampleBufferDisplayLayer.self
    }

    var displayLayer: AVSampleBufferDisplayLayer {
        return layer as! AVSampleBufferDisplayLayer
    }
}

/// Shows the iPhone screen. H.264 frames are decoded in hardware by the display layer.
final class MirrorView: UIView {
    private let display = DisplayView()
    private var formatDesc: CMFormatDescription?   // network queue only
    private var orientation: UInt8 = 1             // main thread only
    private var hadFrame = false                   // main thread only
    var onFirstFrame: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .black
        clipsToBounds = true
        display.displayLayer.videoGravity = .resizeAspect
        addSubview(display)
    }

    required init?(coder: NSCoder) {
        fatalError("not used")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // CGImagePropertyOrientation values: 6 = right, 8 = left, 3 = down.
        let rotated = orientation == 5 || orientation == 6 || orientation == 7 || orientation == 8
        let angle: CGFloat
        switch orientation {
        case 6: angle = .pi / 2
        case 8: angle = -.pi / 2
        case 3: angle = .pi
        default: angle = 0
        }
        display.transform = .identity
        display.bounds = CGRect(x: 0, y: 0,
                                width: rotated ? bounds.height : bounds.width,
                                height: rotated ? bounds.width : bounds.height)
        display.center = CGPoint(x: bounds.midX, y: bounds.midY)
        display.transform = CGAffineTransform(rotationAngle: angle)
    }

    /// Called on the network queue.
    func handle(kind: UInt8, data: Data) {
        switch kind {
        case 0:
            formatDesc = nil
            DispatchQueue.main.async { [weak self] in
                self?.hadFrame = false
                self?.display.displayLayer.flushAndRemoveImage()
            }
        case Kind.videoFormat.rawValue:
            makeFormat(data)
        case Kind.videoFrame.rawValue:
            makeFrame(data)
        default:
            break
        }
    }

    private func makeFormat(_ data: Data) {
        guard let parsed = Packets.parseVideoFormat(data) else { return }
        let sps = parsed.sps
        let pps = parsed.pps
        var fmt: CMFormatDescription?
        let status: OSStatus = sps.withUnsafeBytes { (spsRaw: UnsafeRawBufferPointer) -> OSStatus in
            return pps.withUnsafeBytes { (ppsRaw: UnsafeRawBufferPointer) -> OSStatus in
                guard let s = spsRaw.bindMemory(to: UInt8.self).baseAddress,
                      let p = ppsRaw.bindMemory(to: UInt8.self).baseAddress else { return -1 }
                let pointers: [UnsafePointer<UInt8>] = [s, p]
                let sizes: [Int] = [sps.count, pps.count]
                return CMVideoFormatDescriptionCreateFromH264ParameterSets(
                    allocator: kCFAllocatorDefault,
                    parameterSetCount: 2,
                    parameterSetPointers: pointers,
                    parameterSetSizes: sizes,
                    nalUnitHeaderLength: 4,
                    formatDescriptionOut: &fmt)
            }
        }
        if status == noErr {
            formatDesc = fmt
        }
    }

    private func makeFrame(_ data: Data) {
        guard let fmt = formatDesc, data.count > 5 else { return }
        let orient = data.byte(0)
        let avcc = data.part(1, data.count)
        let length = avcc.count

        var block: CMBlockBuffer?
        var status = CMBlockBufferCreateWithMemoryBlock(
            allocator: kCFAllocatorDefault,
            memoryBlock: nil,
            blockLength: length,
            blockAllocator: kCFAllocatorDefault,
            customBlockSource: nil,
            offsetToData: 0,
            dataLength: length,
            flags: 0,
            blockBufferOut: &block)
        guard status == kCMBlockBufferNoErr, let blockBuffer = block else { return }

        status = avcc.withUnsafeBytes { (raw: UnsafeRawBufferPointer) -> OSStatus in
            guard let base = raw.baseAddress else { return -1 }
            return CMBlockBufferReplaceDataBytes(with: base, blockBuffer: blockBuffer,
                                                 offsetIntoDestination: 0, dataLength: length)
        }
        guard status == kCMBlockBufferNoErr else { return }

        var sample: CMSampleBuffer?
        var sizes = [length]
        status = CMSampleBufferCreateReady(
            allocator: kCFAllocatorDefault,
            dataBuffer: blockBuffer,
            formatDescription: fmt,
            sampleCount: 1,
            sampleTimingEntryCount: 0,
            sampleTimingArray: nil,
            sampleSizeEntryCount: 1,
            sampleSizeArray: &sizes,
            sampleBufferOut: &sample)
        guard status == noErr, let sampleBuffer = sample else { return }

        if let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: true),
           CFArrayGetCount(attachments) > 0 {
            let dict = unsafeBitCast(CFArrayGetValueAtIndex(attachments, 0), to: CFMutableDictionary.self)
            CFDictionarySetValue(dict,
                                 Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(),
                                 Unmanaged.passUnretained(kCFBooleanTrue).toOpaque())
        }

        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            if self.orientation != orient {
                self.orientation = orient
                self.setNeedsLayout()
            }
            let layer = self.display.displayLayer
            if layer.status == .failed {
                layer.flush()
            }
            layer.enqueue(sampleBuffer)
            if !self.hadFrame {
                self.hadFrame = true
                self.onFirstFrame?()
            }
        }
    }
}
