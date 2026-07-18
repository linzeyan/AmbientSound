import Foundation

/// A favorited mixer combination: which sounds play together and at what
/// per-sound volume. Referenced by Favorite records via type .mix.
struct SavedMix: Identifiable, Codable, Equatable {
    struct Track: Codable, Equatable {
        let soundId: String
        var volume: Float
    }

    let id: String
    var name: String
    var tracks: [Track]
    let createdAt: Date
    /// Lets the enable-time cloud merge keep the newer edit when the same
    /// mix was renamed/re-balanced on two devices.
    var updatedAt: Date
}
