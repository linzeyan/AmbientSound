import Foundation

/// A user-imported sound: the audio file lives in the app container
/// (Application Support/UserSounds); this record carries the card metadata
/// the user can edit (name + single-character glyph).
struct CustomSound: Identifiable, Codable, Equatable {
    let id: String
    var name: String
    var glyph: String
    let fileName: String
    let createdAt: Date
}
