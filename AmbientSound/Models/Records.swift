import Foundation

/// What a favorite/recent entry points at (moonseal: 'sound' | 'mix' | 'story').
/// `.mix` and `.story` are legacy-only: no current UI creates them, but they
/// must keep decoding — an unknown case would fail the whole stored array and
/// silently wipe the user's favorites/recents.
enum RefType: String, Codable {
    case sound
    case mix
    case story
}

struct Favorite: Identifiable, Codable, Equatable {
    let id: UUID
    let type: RefType
    let refId: String
    let addedAt: Date
}

struct RecentEntry: Identifiable, Codable, Equatable {
    let id: UUID
    let type: RefType
    let refId: String
    let playedAt: Date
}
