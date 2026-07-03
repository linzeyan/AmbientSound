import Foundation
import Combine

@MainActor
final class FavoritesStore: ObservableObject {
    @Published private(set) var favorites: [Favorite] = []

    private let repo: FavoritesRepo

    init(repo: FavoritesRepo = FavoritesRepo()) {
        self.repo = repo
        favorites = repo.listAll()
        NotificationCenter.default.addObserver(
            forName: CloudSync.didApplyRemoteChanges, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.favorites = self.repo.listAll()
            }
        }
    }

    func isFavorite(type: RefType, refId: String) -> Bool {
        favorites.contains { $0.type == type && $0.refId == refId }
    }

    func toggle(type: RefType, refId: String) {
        if let existing = favorites.first(where: { $0.type == type && $0.refId == refId }) {
            repo.remove(id: existing.id)
        } else {
            repo.add(type: type, refId: refId)
        }
        favorites = repo.listAll()
    }

    func remove(id: UUID) {
        repo.remove(id: id)
        favorites = repo.listAll()
    }
}
