import Foundation

/// Minimal surface of NSUbiquitousKeyValueStore so tests can inject a fake.
protocol CloudKeyValueStore: AnyObject {
    func data(forKey aKey: String) -> Data?
    func set(_ aData: Data?, forKey aKey: String)
    @discardableResult
    func synchronize() -> Bool
}

extension NSUbiquitousKeyValueStore: CloudKeyValueStore {}

/// Mirrors 我的 data (favorites / recents / custom-sound metadata) between
/// local UserDefaults and iCloud Key-Value Store. Custom-sound audio files
/// travel separately via the iCloud Drive container (CustomSoundsRepo). Settings stay device-local on
/// purpose — appearance and volume are per-device preferences.
///
/// Strategy: a one-time union merge when the user enables sync (nothing is
/// lost from either device), then whole-key last-writer-wins mirroring, so
/// deletions propagate. KVS quota is 1 MB — orders of magnitude above this
/// app's data volume.
///
/// Not an actor: setEnabled must be called from the main thread (SettingsStore
/// is @MainActor) and both observers are pinned to the main queue, so all
/// mutable state stays main-thread-confined.
final class CloudSync {
    /// Posted after remote data has been written into UserDefaults; stores
    /// and views reload from their repos when they receive it.
    static let didApplyRemoteChanges = Notification.Name("CloudSync.didApplyRemoteChanges")

    private let cloud: CloudKeyValueStore
    private let defaults: UserDefaults
    private var observers: [NSObjectProtocol] = []
    private(set) var enabled = false

    init(cloud: CloudKeyValueStore = NSUbiquitousKeyValueStore.default,
         defaults: UserDefaults = .standard) {
        self.cloud = cloud
        self.defaults = defaults
    }

    deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    func setEnabled(_ on: Bool) {
        guard on != enabled else { return }
        enabled = on
        if on {
            mergeAll()
            startObserving()
        } else {
            observers.forEach(NotificationCenter.default.removeObserver)
            observers = []
        }
    }

    // MARK: - Merge (enable-time union, pure and unit-tested)

    static func mergeFavorites(_ a: [Favorite], _ b: [Favorite]) -> [Favorite] {
        var seen = Set<String>()
        return (a + b)
            .sorted { $0.addedAt > $1.addedAt }
            .filter { seen.insert("\($0.type.rawValue)|\($0.refId)").inserted }
    }

    static func mergeRecents(_ a: [RecentEntry], _ b: [RecentEntry]) -> [RecentEntry] {
        var seen = Set<String>()
        return Array(
            (a + b)
                .sorted { $0.playedAt > $1.playedAt }
                .filter { seen.insert("\($0.type.rawValue)|\($0.refId)").inserted }
                .prefix(RecentsRepo.maxRecents)
        )
    }

    static func mergeCustomSounds(_ a: [CustomSound], _ b: [CustomSound]) -> [CustomSound] {
        var seen = Set<String>()
        return (a + b)
            .sorted { $0.createdAt < $1.createdAt }
            .filter { seen.insert($0.id).inserted }
    }

    static func mergeCustomTones(_ a: [CustomTone], _ b: [CustomTone]) -> [CustomTone] {
        var seen = Set<String>()
        return (a + b)
            .sorted { $0.createdAt < $1.createdAt }
            .filter { seen.insert($0.id).inserted }
    }

    static func mergeCustomDrones(_ a: [CustomDrone], _ b: [CustomDrone]) -> [CustomDrone] {
        var seen = Set<String>()
        return (a + b)
            .sorted { $0.createdAt < $1.createdAt }
            .filter { seen.insert($0.id).inserted }
    }

    static func mergeCustomShepards(_ a: [CustomShepard], _ b: [CustomShepard]) -> [CustomShepard] {
        var seen = Set<String>()
        return (a + b)
            .sorted { $0.createdAt < $1.createdAt }
            .filter { seen.insert($0.id).inserted }
    }

    /// Newest edit wins per mix id, so a rename/re-balance made on one
    /// device survives the enable-time union.
    static func mergeMixes(_ a: [SavedMix], _ b: [SavedMix]) -> [SavedMix] {
        var seen = Set<String>()
        return (a + b)
            .sorted { $0.updatedAt > $1.updatedAt }
            .filter { seen.insert($0.id).inserted }
    }

    // MARK: - Plumbing

    private func mergeAll() {
        mergeKey(FavoritesRepo.storageKey, [Favorite].self, Self.mergeFavorites)
        mergeKey(RecentsRepo.storageKey, [RecentEntry].self, Self.mergeRecents)
        mergeKey(CustomSoundsRepo.storageKey, [CustomSound].self, Self.mergeCustomSounds)
        mergeKey(CustomTonesRepo.storageKey, [CustomTone].self, Self.mergeCustomTones)
        mergeKey(CustomDronesRepo.storageKey, [CustomDrone].self, Self.mergeCustomDrones)
        mergeKey(CustomShepardsRepo.storageKey, [CustomShepard].self, Self.mergeCustomShepards)
        mergeKey(MixesRepo.storageKey, [SavedMix].self, Self.mergeMixes)
        cloud.synchronize()
    }

    private func mergeKey<T: Codable>(_ key: String, _ type: [T].Type, _ merge: ([T], [T]) -> [T]) {
        let local = decode(type, defaults.data(forKey: key))
        let remote = decode(type, cloud.data(forKey: key))
        guard let data = try? JSONEncoder().encode(merge(local, remote)) else { return }
        defaults.set(data, forKey: key)
        cloud.set(data, forKey: key)
    }

    private func decode<T: Codable>(_ type: [T].Type, _ data: Data?) -> [T] {
        data.flatMap { try? JSONDecoder().decode(type, from: $0) } ?? []
    }

    private func startObserving() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: cloud, queue: .main
        ) { [weak self] _ in
            self?.pullAll()
        })
        observers.append(center.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: defaults, queue: .main
        ) { [weak self] _ in
            self?.pushAll()
        })
    }

    /// Remote → local. A nil cloud value never deletes local data (a fresh
    /// device would otherwise wipe the established one).
    private func pullAll() {
        var applied = false
        for key in Self.syncedKeys {
            guard let data = cloud.data(forKey: key), data != defaults.data(forKey: key) else { continue }
            defaults.set(data, forKey: key)
            applied = true
        }
        if applied {
            NotificationCenter.default.post(name: Self.didApplyRemoteChanges, object: nil)
        }
    }

    /// Local → remote. Fires on every defaults write; the equality check makes
    /// echoes from pullAll a no-op.
    private func pushAll() {
        var pushed = false
        for key in Self.syncedKeys {
            guard let data = defaults.data(forKey: key), data != cloud.data(forKey: key) else { continue }
            cloud.set(data, forKey: key)
            pushed = true
        }
        if pushed {
            cloud.synchronize()
        }
    }

    private static let syncedKeys = [
        FavoritesRepo.storageKey,
        RecentsRepo.storageKey,
        CustomSoundsRepo.storageKey,
        CustomTonesRepo.storageKey,
        CustomDronesRepo.storageKey,
        CustomShepardsRepo.storageKey,
        MixesRepo.storageKey,
    ]
}
