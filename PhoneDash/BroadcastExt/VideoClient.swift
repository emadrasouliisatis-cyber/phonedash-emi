import Foundation
import Network

/// Finds the iPad's video service and streams frames to it.
/// When the link is slow, non key frames are dropped and a new key frame is requested.
final class VideoClient {
    /// Called on the network queue.
    var onNeedKeyFrame: (() -> Void)?

    private let queue = DispatchQueue(label: "ext.video")
    private var browser: NWBrowser?
    private var conn: FramedConnection?
    private var pending = 0
    private var waitingForKey = true
    private let stateLock = NSLock()
    private var connected = false

    var isConnected: Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        return connected
    }

    private func setConnected(_ value: Bool) {
        stateLock.lock()
        connected = value
        stateLock.unlock()
    }

    private func params() -> NWParameters {
        let p = NWParameters.tcp
        p.includePeerToPeer = true
        return p
    }

    func start() {
        queue.async { self.startBrowser() }
    }

    func stop() {
        queue.async {
            self.browser?.cancel()
            self.browser = nil
            self.conn?.cancel()
            self.conn = nil
            self.setConnected(false)
        }
    }

    private func startBrowser() {
        browser?.cancel()
        let b = NWBrowser(for: .bonjour(type: PD.videoService, domain: nil), using: params())
        b.browseResultsChangedHandler = { [weak self] results, _ in
            self?.tryConnect(results)
        }
        b.stateUpdateHandler = { [weak self] state in
            if case .failed = state {
                self?.queue.asyncAfter(deadline: .now() + 2) { self?.startBrowser() }
            }
        }
        browser = b
        b.start(queue: queue)
    }

    private func tryConnect(_ results: Set<NWBrowser.Result>) {
        guard conn == nil, let result = results.first else { return }
        let fc = FramedConnection(NWConnection(to: result.endpoint, using: params()))
        fc.onReady = { [weak self] in
            guard let self = self else { return }
            self.pending = 0
            self.waitingForKey = true
            self.setConnected(true)
            self.onNeedKeyFrame?()
        }
        fc.onClosed = { [weak self, weak fc] in
            guard let self = self, let fc = fc, self.conn === fc else { return }
            self.conn = nil
            self.setConnected(false)
            self.queue.asyncAfter(deadline: .now() + 1) {
                if let b = self.browser {
                    self.tryConnect(b.browseResults)
                }
            }
        }
        conn = fc
        fc.start(queue: queue)
    }

    /// `essential` = format packets and key frames (never dropped).
    func send(kind: Kind, payload: Data, essential: Bool) {
        queue.async {
            guard let c = self.conn, c.isReady else { return }
            if !essential {
                if self.waitingForKey { return }
                if self.pending > 4 {
                    self.waitingForKey = true
                    self.onNeedKeyFrame?()
                    return
                }
            } else if kind == .videoFrame {
                self.waitingForKey = false
            }
            self.pending += 1
            c.send(kind: kind.rawValue, payload: payload) { [weak self] in
                guard let self = self else { return }
                self.pending = max(0, self.pending - 1)
            }
        }
    }
}
