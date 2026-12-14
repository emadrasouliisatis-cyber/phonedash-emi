import UIKit
import Network

extension Notification.Name {
    static let pdConnection = Notification.Name("pdConnection")
    static let pdMessage = Notification.Name("pdMessage")
    static let pdImage = Notification.Name("pdImage")
    static let pdVideoState = Notification.Name("pdVideoState")
}

/// The iPad is the server: it advertises two Bonjour services (control + video)
/// over Wi-Fi peer-to-peer, so no router or internet is needed.
final class PadServer {
    static let shared = PadServer()

    /// Read on the main thread only.
    private(set) var isConnected = false
    private(set) var isVideoActive = false

    private let queue = DispatchQueue(label: "pad.server")
    private var listeners: [NWListener] = []
    private var control: FramedConnection?
    private var video: FramedConnection?
    private var authorized = false
    private var videoSink: ((UInt8, Data) -> Void)?

    func start() {
        queue.async { self.startListeners() }
    }

    /// The sink is called on the network queue. Kind 0 means "video stopped".
    func setVideoSink(_ sink: @escaping (UInt8, Data) -> Void) {
        queue.async { self.videoSink = sink }
    }

    func send(_ msg: Msg) {
        queue.async {
            guard self.authorized else { return }
            self.control?.sendJSON(msg)
        }
    }

    // MARK: - Listeners

    private func startListeners() {
        listeners.forEach { $0.cancel() }
        listeners = []
        if let l = makeListener(type: PD.controlService, handler: { [weak self] c in self?.acceptControl(c) }) {
            listeners.append(l)
        }
        if let l = makeListener(type: PD.videoService, handler: { [weak self] c in self?.acceptVideo(c) }) {
            listeners.append(l)
        }
    }

    private func makeListener(type: String, handler: @escaping (NWConnection) -> Void) -> NWListener? {
        let params = NWParameters.tcp
        params.includePeerToPeer = true
        guard let listener = try? NWListener(using: params) else { return nil }
        listener.service = NWListener.Service(name: "PadDash", type: type)
        listener.newConnectionHandler = handler
        listener.stateUpdateHandler = { [weak self] state in
            if case .failed = state {
                self?.queue.asyncAfter(deadline: .now() + 2) { self?.startListeners() }
            }
        }
        listener.start(queue: queue)
        return listener
    }

    // MARK: - Control connection

    private func acceptControl(_ connection: NWConnection) {
        control?.cancel()
        let fc = FramedConnection(connection)
        fc.onMessage = { [weak self, weak fc] kind, data in
            guard let self = self, let fc = fc, self.control === fc else { return }
            self.handleControl(kind: kind, data: data)
        }
        fc.onClosed = { [weak self, weak fc] in
            guard let self = self, let fc = fc, self.control === fc else { return }
            self.control = nil
            self.authorized = false
            self.setConnected(false)
        }
        control = fc
        authorized = false
        fc.start(queue: queue)
    }

    private func handleControl(kind: UInt8, data: Data) {
        switch kind {
        case Kind.json.rawValue:
            guard let msg = try? JSONDecoder().decode(Msg.self, from: data) else { return }
            if msg.t == "hello" {
                guard msg.s == PD.token else {
                    control?.cancel()
                    return
                }
                authorized = true
                control?.sendJSON(Msg("helloAck"))
                setConnected(true)
                return
            }
            guard authorized else { return }
            post(.pdMessage, ["msg": msg])
        case Kind.image.rawValue:
            guard authorized, let parsed = Packets.parseImage(data) else { return }
            var info: [String: Any] = ["flag": parsed.flag.rawValue, "id": parsed.id]
            if !parsed.jpeg.isEmpty, let image = UIImage(data: parsed.jpeg) {
                info["image"] = image
            }
            post(.pdImage, info)
        default:
            break
        }
    }

    // MARK: - Video connection

    private func acceptVideo(_ connection: NWConnection) {
        video?.cancel()
        let fc = FramedConnection(connection)
        fc.onMessage = { [weak self, weak fc] kind, data in
            guard let self = self, let fc = fc, self.video === fc else { return }
            self.videoSink?(kind, data)
        }
        fc.onReady = { [weak self] in
            self?.setVideo(true)
        }
        fc.onClosed = { [weak self, weak fc] in
            guard let self = self, let fc = fc, self.video === fc else { return }
            self.video = nil
            self.videoSink?(0, Data())
            self.setVideo(false)
        }
        video = fc
        fc.start(queue: queue)
    }

    // MARK: - Helpers

    private func setConnected(_ value: Bool) {
        DispatchQueue.main.async {
            self.isConnected = value
            NotificationCenter.default.post(name: .pdConnection, object: nil)
        }
    }

    private func setVideo(_ value: Bool) {
        DispatchQueue.main.async {
            self.isVideoActive = value
            NotificationCenter.default.post(name: .pdVideoState, object: nil)
        }
    }

    private func post(_ name: Notification.Name, _ info: [String: Any]) {
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: name, object: nil, userInfo: info)
        }
    }
}
