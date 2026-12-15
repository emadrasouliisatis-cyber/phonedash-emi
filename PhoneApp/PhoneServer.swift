import UIKit

/// Web server on port 8080. The iPad opens http://<iPhone address>:8080 in Safari.
final class PhoneServer {
    static let shared = PhoneServer()
    static let port: UInt16 = 8080

    /// Time of the last request from the iPad (main thread).
    private(set) var lastRequest: Date?

    private let queue = DispatchQueue(label: "phone.http")
    private var server: MiniHTTPServer?
    private let music = MusicController()
    private let photos = PhotosProvider()
    private let contacts = ContactsProvider()
    private lazy var page: Data = {
        if let url = Bundle.main.url(forResource: "dashboard", withExtension: "html"),
           let data = try? Data(contentsOf: url) {
            return data
        }
        return Data("<h1>dashboard.html missing</h1>".utf8)
    }()

    func start() {
        let s = MiniHTTPServer(port: PhoneServer.port, queue: queue) { [weak self] request, respond in
            self?.handle(request, respond)
        }
        server = s
        s.start()
    }

    private func handle(_ req: HTTPRequest, _ respond: @escaping (HTTPResponse) -> Void) {
        DispatchQueue.main.async {
            self.lastRequest = Date()
        }

        switch req.path {
        case "/", "/index.html":
            respond(.html(page))

        case "/api/music":
            let command = req.query["cmd"]
            DispatchQueue.main.async {
                if let command = command {
                    self.music.command(command)
                }
                respond(.json(self.music.state()))
            }

        case "/artwork":
            DispatchQueue.main.async {
                if let data = self.music.artwork() {
                    respond(.jpeg(data, cache: true))
                } else {
                    respond(.notFound)
                }
            }

        case "/api/photos":
            photos.authorize { [weak self] ok in
                guard let self = self else { return }
                if ok {
                    respond(.json(PhotosReply(ok: true, ids: self.photos.latestIds(limit: 500))))
                } else {
                    respond(.json(PhotosReply(ok: false, ids: [])))
                }
            }

        case "/photo":
            guard let id = req.query["id"], !id.isEmpty else {
                respond(.notFound)
                return
            }
            photos.image(id: id, full: req.query["size"] == "full") { data in
                if let data = data {
                    respond(.jpeg(data, cache: true))
                } else {
                    respond(.notFound)
                }
            }

        case "/api/contacts":
            contacts.fetch { items in
                respond(.json(ContactsReply(ok: items != nil, contacts: items ?? [])))
            }

        case "/api/call":
            let number = req.query["n"] ?? ""
            let name = req.query["name"] ?? ""
            DispatchQueue.main.async {
                guard let url = ActionRunner.phoneURL(number) else {
                    respond(.json(NoticeReply(notice: "شمارهٔ نامعتبر است.")))
                    return
                }
                let who = name.isEmpty ? number : name
                ActionRunner.shared.run(url, label: "تماس با \(who) — برای شماره‌گیری لمس کنید") { text in
                    respond(.json(NoticeReply(notice: text)))
                }
            }

        case "/api/nav":
            let app = req.query["app"] ?? ""
            let query = req.query["q"]
            DispatchQueue.main.async {
                guard let url = ActionRunner.mapURL(app: app, query: query) else {
                    respond(.json(NoticeReply(notice: "آدرس نقشه نامعتبر است.")))
                    return
                }
                ActionRunner.shared.run(url, label: "باز کردن مسیریابی — لمس کنید") { text in
                    respond(.json(NoticeReply(notice: text)))
                }
            }

        default:
            respond(.notFound)
        }
    }
}

/// IPv4 addresses of the iPhone on Wi-Fi (en*) and Personal Hotspot (bridge*).
enum NetInfo {
    static func addresses() -> [(name: String, ip: String)] {
        var result: [(name: String, ip: String)] = []
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return [] }
        defer { freeifaddrs(ifaddr) }

        var pointer: UnsafeMutablePointer<ifaddrs>? = first
        while let p = pointer {
            let flags = Int32(p.pointee.ifa_flags)
            if let addr = p.pointee.ifa_addr,
               addr.pointee.sa_family == UInt8(AF_INET),
               (flags & IFF_UP) != 0,
               (flags & IFF_LOOPBACK) == 0 {
                let name = String(cString: p.pointee.ifa_name)
                if name.hasPrefix("en") || name.hasPrefix("bridge") {
                    var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    if getnameinfo(addr, socklen_t(addr.pointee.sa_len), &host, socklen_t(host.count),
                                   nil, 0, NI_NUMERICHOST) == 0 {
                        result.append((name, String(cString: host)))
                    }
                }
            }
            pointer = p.pointee.ifa_next
        }
        return result
    }
}
