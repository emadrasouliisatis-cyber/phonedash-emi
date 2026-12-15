import Foundation

/// Data types sent as JSON to the dashboard page on the iPad.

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

struct PhotosReply: Codable {
    var ok: Bool
    var ids: [String]
}

struct ContactsReply: Codable {
    var ok: Bool
    var contacts: [ContactItem]
}

struct NoticeReply: Codable {
    var notice: String?
}
