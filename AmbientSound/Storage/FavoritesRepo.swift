import Foundation

/// UserDefaults-backed favorites (moonseal keeps these in IndexedDB; the data
/// volume here is tiny, so a single JSON-encoded array is enough).
final class FavoritesRepo {
    static let storageKey = "favorites.v1"

    private let defaults: UserDefaults
    private let key = FavoritesRepo.storageKey

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Newest first. Sounds and saved mixes surface; legacy story favorites
    /// (from before 夜讀 was removed) stay stored but hidden.
    func listAll() -> [Favorite] {
        defaults.loadJSON([Favorite].self, forKey: key)?
            .filter { $0.type != .story }
            .sorted { $0.addedAt > $1.addedAt } ?? []
    }

    func listByType(_ type: RefType) -> [Favorite] {
        listAll().filter { $0.type == type }
    }

    func isFavorite(type: RefType, refId: String) -> Bool {
        listAll().contains { $0.type == type && $0.refId == refId }
    }

    @discardableResult
    func add(type: RefType, refId: String) -> Favorite {
        let record = Favorite(id: UUID(), type: type, refId: refId, addedAt: Date())
        var all = listAll()
        all.append(record)
        defaults.saveJSON(all, forKey: key)
        return record
    }

    func remove(id: UUID) {
        var all = listAll()
        all.removeAll { $0.id == id }
        defaults.saveJSON(all, forKey: key)
    }
}
