import ReplayKit
import CoreMedia

/// Screen broadcast extension: receives the iPhone screen from iOS,
/// encodes it to H.264 and sends it to the iPad.
final class SampleHandler: RPBroadcastSampleHandler {
    private let client = VideoClient()
    private var encoder: H264Encoder?
    private var lastTime: Double = -1

    override func broadcastStarted(withSetupInfo setupInfo: [String: NSObject]?) {
        client.onNeedKeyFrame = { [weak self] in
            self?.encoder?.requestKeyFrame()
        }
        client.start()
    }

    override func broadcastFinished() {
        client.stop()
        encoder?.invalidate()
        encoder = nil
    }

    override func processSampleBuffer(_ sampleBuffer: CMSampleBuffer, with sampleBufferType: RPSampleBufferType) {
        guard sampleBufferType == .video,
              client.isConnected,
              let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        // Limit to about 30 frames per second.
        let pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        let t = CMTimeGetSeconds(pts)
        if lastTime >= 0 && t - lastTime < 0.03 { return }
        lastTime = t

        var orientation: UInt8 = 1
        if let n = CMGetAttachment(sampleBuffer, key: RPVideoSampleOrientationKey as CFString,
                                   attachmentModeOut: nil) as? NSNumber {
            orientation = n.uint8Value
        }

        if encoder == nil {
            let width = Int32(CVPixelBufferGetWidth(pixelBuffer))
            let height = Int32(CVPixelBufferGetHeight(pixelBuffer))
            guard let enc = H264Encoder(width: width, height: height) else { return }
            let client = self.client
            enc.onFormat = { sps, pps in
                client.send(kind: .videoFormat, payload: Packets.videoFormat(sps: sps, pps: pps), essential: true)
            }
            enc.onFrame = { data, isKey, orient in
                client.send(kind: .videoFrame, payload: Packets.videoFrame(orientation: orient, avcc: data), essential: isKey)
            }
            encoder = enc
        }
        encoder?.encode(pixelBuffer, pts: pts, orientation: orientation)
    }
}
