import Foundation
import Network

struct HTTPRequest {
    let method: String
    let path: String
    let query: [String: String]
}

struct HTTPResponse {
    var status: Int
    var contentType: String
    var body: Data
    var cache: Bool = false

    static func json<T: Encodable>(_ value: T) -> HTTPResponse {
        let data = (try? JSONEncoder().encode(value)) ?? Data("{}".utf8)
        return HTTPResponse(status: 200, contentType: "application/json; charset=utf-8", body: data)
    }

    static func html(_ data: Data) -> HTTPResponse {
        return HTTPResponse(status: 200, contentType: "text/html; charset=utf-8", body: data)
    }

    static func jpeg(_ data: Data, cache: Bool = false) -> HTTPResponse {
        return HTTPResponse(status: 200, contentType: "image/jpeg", body: data, cache: cache)
    }

    static func text(_ s: String, status: Int = 200) -> HTTPResponse {
        return HTTPResponse(status: status, contentType: "text/plain; charset=utf-8", body: Data(s.utf8))
    }

    static let notFound = HTTPResponse(status: 404, contentType: "text/plain", body: Data("not found".utf8))
}

/// A very small HTTP/1.1 server (one request per connection) on a fixed port.
/// It listens on every network interface: Wi-Fi and the iPhone's Personal Hotspot.
final class MiniHTTPServer {
    typealias Handler = (HTTPRequest, @escaping (HTTPResponse) -> Void) -> Void

    private let port: UInt16
    private let queue: DispatchQueue
    private let handler: Handler
    private var listener: NWListener?
    private var stopped = false

    init(port: UInt16, queue: DispatchQueue, handler: @escaping Handler) {
        self.port = port
        self.queue = queue
        self.handler = handler
    }

    func start() {
        queue.async {
            self.stopped = false
            self.startListener()
        }
    }

    func stop() {
        queue.async {
            self.stopped = true
            self.listener?.cancel()
            self.listener = nil
        }
    }

    private func startListener() {
        guard !stopped, listener == nil, let p = NWEndpoint.Port(rawValue: port) else { return }
        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        guard let l = try? NWListener(using: params, on: p) else {
            retry()
            return
        }
        l.newConnectionHandler = { [weak self] connection in
            self?.serve(connection)
        }
        l.stateUpdateHandler = { [weak self, weak l] state in
            guard let self = self else { return }
            if case .failed = state {
                l?.cancel()
                if self.listener === l {
                    self.listener = nil
                }
                self.retry()
            }
        }
        listener = l
        l.start(queue: queue)
    }

    private func retry() {
        queue.asyncAfter(deadline: .now() + 2) { [weak self] in
            self?.startListener()
        }
    }

    private func serve(_ connection: NWConnection) {
        connection.start(queue: queue)
        read(connection, Data())
        // Safety net: never keep a connection longer than 30 seconds.
        queue.asyncAfter(deadline: .now() + 30) {
            connection.cancel()
        }
    }

    private func read(_ connection: NWConnection, _ buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16384) { [weak self] data, _, isComplete, error in
            guard let self = self else {
                connection.cancel()
                return
            }
            var buf = buffer
            if let data = data {
                buf.append(data)
            }
            if let end = buf.range(of: Data([13, 10, 13, 10])) {
                let head = String(decoding: buf[buf.startIndex..<end.lowerBound], as: UTF8.self)
                guard let request = MiniHTTPServer.parse(head) else {
                    self.send(connection, .text("bad request", status: 400))
                    return
                }
                self.handler(request) { response in
                    self.send(connection, response)
                }
            } else if isComplete || error != nil || buf.count > 65536 {
                connection.cancel()
            } else {
                self.read(connection, buf)
            }
        }
    }

    static func parse(_ head: String) -> HTTPRequest? {
        guard let line = head.components(separatedBy: "\r\n").first else { return nil }
        let parts = line.split(separator: " ")
        guard parts.count >= 2 else { return nil }
        let target = String(parts[1])
        let components = URLComponents(string: "http://localhost" + target)
        var query: [String: String] = [:]
        for item in components?.queryItems ?? [] {
            query[item.name] = item.value ?? ""
        }
        return HTTPRequest(method: String(parts[0]), path: components?.path ?? target, query: query)
    }

    private func send(_ connection: NWConnection, _ r: HTTPResponse) {
        var head = "HTTP/1.1 \(r.status) \(r.status == 200 ? "OK" : "Error")\r\n"
        head += "Content-Type: \(r.contentType)\r\n"
        head += "Content-Length: \(r.body.count)\r\n"
        head += r.cache ? "Cache-Control: max-age=86400\r\n" : "Cache-Control: no-store\r\n"
        head += "Access-Control-Allow-Origin: *\r\n"
        head += "Connection: close\r\n\r\n"
        var data = Data(head.utf8)
        data.append(r.body)
        connection.send(content: data, contentContext: .defaultMessage, isComplete: true, completion: .contentProcessed({ _ in
            connection.cancel()
        }))
    }
}
