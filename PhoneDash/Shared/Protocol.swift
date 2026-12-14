import Foundation

/// Constants shared by the iPhone app, the broadcast extension and the iPad app.
enum PD {
    static let controlService = "_phonedash._tcp"
    static let videoService = "_pdvideo._tcp"
    /// Simple shared code so that other devices on the same network cannot connect.
    static let token = "phonedash-pair-v1"
}

/// Type byte at the start of every framed message.
enum Kind: UInt8 {
    case json = 1          // payload: JSON encoded Msg
    case image = 2         // payload: [flag:1][idLen:2][id][jpeg]
    case videoFormat = 10  // payload: [spsLen:4][sps][ppsLen:4][pps]
    case videoFrame = 11   // payload: [orientation:1][AVCC h264 data]
}

enum ImageFlag: UInt8 {
    case thumb = 0
    case full = 1
    case artwork = 2
}

struct MusicState: Codable {
    var title: String?
    var artist: String?
    var album: String?
    var playing: Bool
    var duration: Double
    var position: Double
    var itemId: UInt64
    var authorized: Bool
}

struct ContactItem: Codable {
    var name: String
    var phones: [String]
}

/// Control message. `t` is the message type, the other fields depend on it.
struct Msg: Codable {
    var t: String
    var s: String?
    var s2: String?
    var i: Int?
    var music: MusicState?
    var ids: [String]?
    var contacts: [ContactItem]?

    init(_ t: String, s: String? = nil, s2: String? = nil, i: Int? = nil) {
        self.t = t
        self.s = s
        self.s2 = s2
        self.i = i
    }
}

extension Data {
    func byte(_ i: Int) -> UInt8 {
        return self[startIndex + i]
    }

    func part(_ from: Int, _ to: Int) -> Data {
        return subdata(in: (startIndex + from)..<(startIndex + to))
    }

    func uint32(at i: Int) -> Int {
        return (Int(byte(i)) << 24) | (Int(byte(i + 1)) << 16) | (Int(byte(i + 2)) << 8) | Int(byte(i + 3))
    }

    mutating func appendUInt32(_ v: Int) {
        append(contentsOf: [UInt8((v >> 24) & 0xff), UInt8((v >> 16) & 0xff), UInt8((v >> 8) & 0xff), UInt8(v & 0xff)])
    }
}

enum Packets {
    static func image(flag: ImageFlag, id: String, jpeg: Data) -> Data {
        let idData = Data(id.utf8)
        var d = Data([flag.rawValue, UInt8((idData.count >> 8) & 0xff), UInt8(idData.count & 0xff)])
        d.append(idData)
        d.append(jpeg)
        return d
    }

    static func parseImage(_ d: Data) -> (flag: ImageFlag, id: String, jpeg: Data)? {
        guard d.count >= 3, let flag = ImageFlag(rawValue: d.byte(0)) else { return nil }
        let idLen = (Int(d.byte(1)) << 8) | Int(d.byte(2))
        guard d.count >= 3 + idLen else { return nil }
        let id = String(decoding: d.part(3, 3 + idLen), as: UTF8.self)
        return (flag, id, d.part(3 + idLen, d.count))
    }

    static func videoFormat(sps: Data, pps: Data) -> Data {
        var d = Data()
        d.appendUInt32(sps.count)
        d.append(sps)
        d.appendUInt32(pps.count)
        d.append(pps)
        return d
    }

    static func parseVideoFormat(_ d: Data) -> (sps: Data, pps: Data)? {
        guard d.count >= 8 else { return nil }
        let spsLen = d.uint32(at: 0)
        guard d.count >= 8 + spsLen else { return nil }
        let sps = d.part(4, 4 + spsLen)
        let ppsLen = d.uint32(at: 4 + spsLen)
        guard d.count >= 8 + spsLen + ppsLen else { return nil }
        let pps = d.part(8 + spsLen, 8 + spsLen + ppsLen)
        return (sps, pps)
    }

    static func videoFrame(orientation: UInt8, avcc: Data) -> Data {
        var d = Data([orientation])
        d.append(avcc)
        return d
    }
}
