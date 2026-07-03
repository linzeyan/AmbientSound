import Foundation

final class RecentsRepo {
    static let maxRecents = 20

    static let storageKey = "recents.v1"

    private let defaults: UserDefaults
    private let key = RecentsRepo.storageKey

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Records a play: same (type, refId) moves to top, list truncated to 20.
    func push(type: RefType, refId: String) {
        var all = listRecent()
        all.removeAll { $0.type == type && $0.refId == refId }
        all.insert(RecentEntry(id: UUID(), type: type, refId: refId, playedAt: Date()), at: 0)
        defaults.saveJSON(Array(all.prefix(Self.maxRecents)), forKey: key)
    }

    /// Newest first. Legacy story entries (from before 夜讀 was removed)
    /// stay stored but are hidden from every caller.
    func listRecent() -> [RecentEntry] {
        defaults.loadJSON([RecentEntry].self, forKey: key)?
            .filter { $0.type == .sound }
            .sorted { $0.playedAt > $1.playedAt } ?? []
    }

    func clear() {
        defaults.removeObject(forKey: key)
    }
}
