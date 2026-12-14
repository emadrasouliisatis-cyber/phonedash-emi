import UIKit
import Network

/// Finds the iPad (Bonjour over Wi-Fi peer-to-peer, no internet needed),
/// connects to it and answers its requests.
final class PhoneClient {
    static let shared = PhoneClient()

    /// Called on the main thread.
    var onStatus: ((String) -> Void)?
    private(set) var lastStatus = "در حال آماده‌سازی…"

    private let queue = DispatchQueue(label: "phone.client")
    private var browser: NWBrowser?
    private var conn: FramedConnection?
    private var timer: DispatchSourceTimer?
    private var lastItemId: UInt64 = 0     // main thread
    private let deviceName = UIDevice.current.name

    private let music = MusicController()
    private let photos = PhotosProvider()
    private let contacts = ContactsProvider()

    func start() {
        queue.async { self.startBrowser() }
    }

    private func params() -> NWParameters {
        let p = NWParameters.tcp
        p.includePeerToPeer = true
        return p
    }

    // MARK: - Discovery and connection

    private func startBrowser() {
        browser?.cancel()
        let b = NWBrowser(for: .bonjour(type: PD.controlService, domain: nil), using: params())
        b.browseResultsChangedHandler = { [weak self] results, _ in
            self?.tryConnect(results)
        }
        b.stateUpdateHandler = { [weak self] state in
            if case .failed = state {
                self?.status("خطا در جستجو؛ تلاش دوباره…")
                self?.queue.asyncAfter(deadline: .now() + 2) { self?.startBrowser() }
            }
        }
        browser = b
        b.start(queue: queue)
        status("در جستجوی آیپد… (اپ PadDash را روی آیپد باز کنید)")
    }

    private func tryConnect(_ results: Set<NWBrowser.Result>) {
        guard conn == nil, let result = results.first else { return }
        let fc = FramedConnection(NWConnection(to: result.endpoint, using: params()))
        fc.onReady = { [weak self, weak fc] in
            guard let self = self, let fc = fc else { return }
            fc.sendJSON(Msg("hello", s: PD.token, s2: self.deviceName))
            self.status("✅ متصل به آیپد")
            self.startTimer()
            self.sendMusic(force: true)
        }
        fc.onMessage = { [weak self] kind, data in
            self?.handle(kind: kind, data: data)
        }
        fc.onClosed = { [weak self, weak fc] in
            guard let self = self, let fc = fc, self.conn === fc else { return }
            self.conn = nil
            self.stopTimer()
            self.status("اتصال قطع شد؛ جستجوی دوباره…")
            self.queue.asyncAfter(deadline: .now() + 1) {
                if let b = self.browser {
                    self.tryConnect(b.browseResults)
                }
            }
        }
        conn = fc
        status("در حال اتصال به آیپد…")
        fc.start(queue: queue)
    }

    private func status(_ text: String) {
        DispatchQueue.main.async {
            self.lastStatus = text
            self.onStatus?(text)
        }
    }

    // MARK: - Requests from the iPad

    private func handle(kind: UInt8, data: Data) {
        guard kind == Kind.json.rawValue,
              let msg = try? JSONDecoder().decode(Msg.self, from: data) else { return }

        switch msg.t {
        case "musicReq":
            sendMusic(force: true)

        case "musicCmd":
            let command = msg.s ?? ""
            DispatchQueue.main.async {
                self.music.command(command)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    self.sendMusic(force: false)
                }
            }

        case "photoListReq":
            photos.authorize { [weak self] ok in
                guard let self = self else { return }
                guard ok else {
                    self.notice("اجازهٔ دسترسی به عکس‌ها در آیفون داده نشده است.")
                    return
                }
                let ids = self.photos.latestIds(limit: 500)
                self.queue.async {
                    var m = Msg("photoList")
                    m.ids = ids
                    self.conn?.sendJSON(m)
                }
            }

        case "photoReq":
            guard let id = msg.s else { return }
            let flag: ImageFlag = (msg.i == Int(ImageFlag.full.rawValue)) ? .full : .thumb
            photos.image(id: id, full: flag == .full) { [weak self] jpeg in
                guard let self = self else { return }
                self.queue.async {
                    self.conn?.send(kind: Kind.image.rawValue,
                                    payload: Packets.image(flag: flag, id: id, jpeg: jpeg ?? Data()))
                }
            }

        case "contactsReq":
            contacts.fetch { [weak self] items in
                guard let self = self else { return }
                guard let items = items else {
                    self.notice("اجازهٔ دسترسی به مخاطبین در آیفون داده نشده است.")
                    return
                }
                self.queue.async {
                    var m = Msg("contacts")
                    m.contacts = items
                    self.conn?.sendJSON(m)
                }
            }

        case "call":
            let number = msg.s ?? ""
            let name = msg.s2 ?? ""
            DispatchQueue.main.async {
                guard let url = ActionRunner.phoneURL(number) else {
                    self.notice("شمارهٔ نامعتبر است.")
                    return
                }
                let who = name.isEmpty ? number : name
                ActionRunner.shared.run(url, label: "تماس با \(who) — برای شماره‌گیری لمس کنید") { text in
                    if let text = text { self.notice(text) }
                }
            }

        case "nav":
            let app = msg.s ?? ""
            let query = msg.s2
            DispatchQueue.main.async {
                guard let url = ActionRunner.mapURL(app: app, query: query) else {
                    self.notice("آدرس نقشه نامعتبر است.")
                    return
                }
                ActionRunner.shared.run(url, label: "باز کردن مسیریابی — لمس کنید") { text in
                    if let text = text { self.notice(text) }
                }
            }

        default:
            break
        }
    }

    private func notice(_ text: String) {
        queue.async {
            self.conn?.sendJSON(Msg("notice", s: text))
        }
    }

    // MARK: - Music state

    private func startTimer() {
        stopTimer()
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + 1, repeating: 1.0)
        t.setEventHandler { [weak self] in
            self?.sendMusic(force: false)
        }
        t.resume()
        timer = t
    }

    private func stopTimer() {
        timer?.cancel()
        timer = nil
    }

    /// Reads the music state on the main thread, then sends it.
    /// The artwork is only sent when the song changes.
    private func sendMusic(force: Bool) {
        DispatchQueue.main.async {
            let state = self.music.state()
            let changed = force || state.itemId != self.lastItemId
            let art = changed ? self.music.artwork() : nil
            if changed {
                self.lastItemId = state.itemId
            }
            self.queue.async {
                guard let c = self.conn, c.isReady else { return }
                var m = Msg("music")
                m.music = state
                c.sendJSON(m)
                if changed {
                    c.send(kind: Kind.image.rawValue,
                           payload: Packets.image(flag: .artwork, id: String(state.itemId), jpeg: art ?? Data()))
                }
            }
        }
    }
}
