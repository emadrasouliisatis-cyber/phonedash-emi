import Foundation
import Network

/// Wraps an NWConnection and sends/receives messages framed as
/// [kind:1][length:4 big endian][payload].
final class FramedConnection {
    let connection: NWConnection
    var onMessage: ((UInt8, Data) -> Void)?
    var onReady: (() -> Void)?
    var onClosed: (() -> Void)?
    private(set) var isReady = false
    private var closed = false
    private static let maxLength = 32 * 1024 * 1024

    init(_ connection: NWConnection) {
        self.connection = connection
    }

    func start(queue: DispatchQueue) {
        connection.stateUpdateHandler = { [weak self] state in
            guard let self = self else { return }
            switch state {
            case .ready:
                self.isReady = true
                self.onReady?()
                self.readHeader()
            case .waiting:
                // No route to the peer at the moment: give up, the owner retries.
                self.connection.cancel()
            case .failed:
                self.finish()
            case .cancelled:
                self.finish()
            default:
                break
            }
        }
        connection.start(queue: queue)
    }

    func cancel() {
        connection.cancel()
    }

    private func finish() {
        guard !closed else { return }
        closed = true
        isReady = false
        connection.cancel()
        let handler = onClosed
        onClosed = nil
        handler?()
    }

    private func readHeader() {
        connection.receive(minimumIncompleteLength: 5, maximumLength: 5) { [weak self] data, _, isComplete, error in
            guard let self = self else { return }
            if let data = data, data.count == 5 {
                let kind = data.byte(0)
                let length = data.uint32(at: 1)
                if length > FramedConnection.maxLength {
                    self.connection.cancel()
                    return
                }
                if length == 0 {
                    self.onMessage?(kind, Data())
                    self.readHeader()
                } else {
                    self.readBody(kind: kind, length: length)
                }
            } else if error != nil || isComplete {
                self.connection.cancel()
            } else {
                self.readHeader()
            }
        }
    }

    private func readBody(kind: UInt8, length: Int) {
        connection.receive(minimumIncompleteLength: length, maximumLength: length) { [weak self] data, _, isComplete, error in
            guard let self = self else { return }
            if let data = data, data.count == length {
                self.onMessage?(kind, data)
                self.readHeader()
            } else if error != nil || isComplete {
                self.connection.cancel()
            } else {
                self.connection.cancel()
            }
        }
    }

    func send(kind: UInt8, payload: Data, completion: (() -> Void)? = nil) {
        var packet = Data(capacity: payload.count + 5)
        packet.append(kind)
        packet.appendUInt32(payload.count)
        packet.append(payload)
        connection.send(content: packet, completion: .contentProcessed({ _ in
            completion?()
        }))
    }

    func sendJSON(_ msg: Msg) {
        guard let data = try? JSONEncoder().encode(msg) else { return }
        send(kind: Kind.json.rawValue, payload: data)
    }
}
