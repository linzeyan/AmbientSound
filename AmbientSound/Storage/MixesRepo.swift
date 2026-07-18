import Foundation

/// UserDefaults-backed saved mixes (same JSON-array pattern as the other
/// repos; mirrored to iCloud KVS by CloudSync when sync is on).
final class MixesRepo {
    static let storageKey = "mixes.v1"
    static let maxNameLength = 50

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Oldest first, so rows keep a stable position in the library.
    func listAll() -> [SavedMix] {
        (defaults.loadJSON([SavedMix].self, forKey: MixesRepo.storageKey) ?? [])
            .sorted { $0.createdAt < $1.createdAt }
    }

    func byId(_ id: String) -> SavedMix? {
        listAll().first { $0.id == id }
    }

    @discardableResult
    func add(name: String, tracks: [SavedMix.Track]) -> SavedMix {
        let now = Date()
        let mix = SavedMix(
            id: UUID().uuidString,
            name: Self.sanitizedName(name),
            tracks: Self.sanitizedTracks(tracks),
            createdAt: now,
            updatedAt: now
        )
        var all = listAll()
        all.append(mix)
        defaults.saveJSON(all, forKey: MixesRepo.storageKey)
        return mix
    }

    func update(_ mix: SavedMix) {
        var all = listAll()
        guard let index = all.firstIndex(where: { $0.id == mix.id }) else { return }
        var updated = mix
        updated.name = Self.sanitizedName(mix.name)
        updated.tracks = Self.sanitizedTracks(mix.tracks)
        updated.updatedAt = Date()
        all[index] = updated
        defaults.saveJSON(all, forKey: MixesRepo.storageKey)
    }

    func delete(id: String) {
        var all = listAll()
        all.removeAll { $0.id == id }
        defaults.saveJSON(all, forKey: MixesRepo.storageKey)
    }

    /// Stored data can arrive via cloud sync, so bounds are enforced on
    /// write here, not just in the UI.
    private static func sanitizedName(_ name: String) -> String {
        String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxNameLength))
    }

    private static func sanitizedTracks(_ tracks: [SavedMix.Track]) -> [SavedMix.Track] {
        tracks.map { SavedMix.Track(soundId: $0.soundId, volume: min(max($0.volume, 0), 1)) }
    }
}
