import ReplayKit
import CoreImage
import ImageIO

/// Screen broadcast extension: keeps the latest screen picture as a small JPEG
/// and serves it at http://<iPhone address>:8081/frame.jpg for the iPad's Safari.
final class SampleHandler: RPBroadcastSampleHandler {
    private let serverQueue = DispatchQueue(label: "ext.http")
    private let encodeQueue = DispatchQueue(label: "ext.encode")
    private var server: MiniHTTPServer?
    private let context = CIContext(options: [.cacheIntermediates: false])
    private let lock = NSLock()
    private var latest: Data?
    private var encoding = false
    private var lastTime: Double = -1

    override func broadcastStarted(withSetupInfo setupInfo: [String: NSObject]?) {
        let s = MiniHTTPServer(port: 8081, queue: serverQueue) { [weak self] request, respond in
            guard let self = self else { return }
            if request.path == "/frame.jpg", let frame = self.currentFrame() {
                respond(.jpeg(frame))
            } else if request.path == "/frame.jpg" {
                respond(.text("no frame yet", status: 503))
            } else {
                respond(.text("PhoneDash mirror"))
            }
        }
        server = s
        s.start()
    }

    override func broadcastFinished() {
        server?.stop()
        server = nil
    }

    private func currentFrame() -> Data? {
        lock.lock()
        defer { lock.unlock() }
        return latest
    }

    override func processSampleBuffer(_ sampleBuffer: CMSampleBuffer, with sampleBufferType: RPSampleBufferType) {
        guard sampleBufferType == .video,
              let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        // About 12 pictures per second is plenty for the old iPad.
        let t = CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(sampleBuffer))
        if lastTime >= 0 && t - lastTime < 0.08 { return }

        lock.lock()
        let busy = encoding
        if !busy { encoding = true }
        lock.unlock()
        if busy { return }
        lastTime = t

        var orientation = CGImagePropertyOrientation.up
        if let n = CMGetAttachment(sampleBuffer, key: RPVideoSampleOrientationKey as CFString,
                                   attachmentModeOut: nil) as? NSNumber,
           let o = CGImagePropertyOrientation(rawValue: n.uint32Value) {
            orientation = o
        }
        // ReplayKit reports how the phone is held. iPhone apps never turn upside down,
        // so "upside down" (for example the phone lying on a table) must not rotate the picture.
        switch orientation {
        case .down, .downMirrored, .upMirrored:
            orientation = .up
        case .leftMirrored:
            orientation = .left
        case .rightMirrored:
            orientation = .right
        default:
            break
        }

        var image = CIImage(cvPixelBuffer: pixelBuffer).oriented(orientation)
        let extent = image.extent
        let scale = min(1.0, 800.0 / max(extent.width, extent.height))
        image = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))

        encodeQueue.async { [weak self] in
            guard let self = self else { return }
            let options: [CIImageRepresentationOption: Any] = [
                CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String): 0.55
            ]
            let data = self.context.jpegRepresentation(of: image,
                                                        colorSpace: CGColorSpaceCreateDeviceRGB(),
                                                        options: options)
            self.lock.lock()
            if let data = data {
                self.latest = data
            }
            self.encoding = false
            self.lock.unlock()
        }
    }
}
