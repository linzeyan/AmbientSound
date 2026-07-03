import XCTest
@testable import AmbientSound

/// In-memory stand-in for NSUbiquitousKeyValueStore.
private final class FakeCloudStore: CloudKeyValueStore {
    var storage: [String: Data] = [:]
    var synchronizeCount = 0

    func data(forKey aKey: String) -> Data? {
        storage[aKey]
    }

    func set(_ aData: Data?, forKey aKey: String) {
        storage[aKey] = aData
    }

    @discardableResult
    func synchronize() -> Bool {
        synchronizeCount += 1
        return true
    }

    /// Simulates iCloud pushing changes from another device.
    func simulateExternalChange() {
        NotificationCenter.default.post(
            name: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: self
        )
    }
}

@MainActor
final class CloudSyncTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!
    private var cloud: FakeCloudStore!
    private var sync: CloudSync!

    override func setUp() {
        super.setUp()
        suiteName = "tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        cloud = FakeCloudStore()
        sync = CloudSync(cloud: cloud, defaults: defaults)
    }

    override func tearDown() {
        sync.setEnabled(false)
        defaults.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    // MARK: - Merge rules

    func testMergeFavoritesUnionsAndDedupesByTypeAndRef() {
        let shared = Favorite(id: UUID(), type: .sound, refId: "ocean", addedAt: Date(timeIntervalSince1970: 100))
        let sharedDupe = Favorite(id: UUID(), type: .sound, refId: "ocean", addedAt: Date(timeIntervalSince1970: 200))
        let localOnly = Favorite(id: UUID(), type: .sound, refId: "rain", addedAt: Date(timeIntervalSince1970: 150))
        let remoteOnly = Favorite(id: UUID(), type: .sound, refId: "wind", addedAt: Date(timeIntervalSince1970: 300))

        let merged = CloudSync.mergeFavorites([shared, localOnly], [sharedDupe, remoteOnly])

        // Same sound favorited on both devices collapses to one entry.
        XCTAssertEqual(merged.count, 3)
        XCTAssertEqual(merged.filter { $0.refId == "ocean" }.count, 1)
        XCTAssertEqual(merged.first?.refId, "wind") // newest first
    }

    func testMergeRecentsKeepsNewestPerItemAndCapsAtTwenty() {
        let old = RecentEntry(id: UUID(), type: .sound, refId: "rain", playedAt: Date(timeIntervalSince1970: 1))
        let newer = RecentEntry(id: UUID(), type: .sound, refId: "rain", playedAt: Date(timeIntervalSince1970: 999_999))
        let filler = (0..<25).map {
            RecentEntry(id: UUID(), type: .sound, refId: "sound-\($0)", playedAt: Date(timeIntervalSince1970: TimeInterval(100 + $0)))
        }

        let merged = CloudSync.mergeRecents([old] + filler, [newer])

        XCTAssertEqual(merged.count, RecentsRepo.maxRecents)
        XCTAssertEqual(merged.first?.refId, "rain")
        XCTAssertEqual(merged.first?.playedAt, newer.playedAt)
    }

    // MARK: - Enable-time behavior

    func testEnablingMergesLocalAndCloudIntoBoth() {
        FavoritesRepo(defaults: defaults).add(type: .sound, refId: "rain")
        let remote = [Favorite(id: UUID(), type: .sound, refId: "ocean", addedAt: Date())]
        cloud.storage[FavoritesRepo.storageKey] = try! JSONEncoder().encode(remote)

        sync.setEnabled(true)

        let localIds = FavoritesRepo(defaults: defaults).listAll().map(\.refId).sorted()
        XCTAssertEqual(localIds, ["ocean", "rain"])
        let cloudFavorites = try! JSONDecoder().decode(
            [Favorite].self, from: cloud.storage[FavoritesRepo.storageKey]!
        )
        XCTAssertEqual(cloudFavorites.map(\.refId).sorted(), ["ocean", "rain"])
    }

    // MARK: - Ongoing mirroring

    func testLocalChangeIsPushedToCloud() {
        sync.setEnabled(true)

        FavoritesRepo(defaults: defaults).add(type: .sound, refId: "wind")

        // UserDefaults.didChangeNotification is delivered synchronously on the
        // posting thread, but the handler hops through a MainActor task.
        let pushed = expectation(description: "pushed to cloud")
        DispatchQueue.main.async { pushed.fulfill() }
        wait(for: [pushed], timeout: 2)

        let cloudFavorites = try! JSONDecoder().decode(
            [Favorite].self, from: cloud.storage[FavoritesRepo.storageKey] ?? Data()
        )
        XCTAssertEqual(cloudFavorites.map(\.refId), ["wind"])
    }

    func testExternalChangeIsAppliedLocallyAndAnnounced() {
        sync.setEnabled(true)
        let remote = [Favorite(id: UUID(), type: .sound, refId: "stream", addedAt: Date())]
        cloud.storage[FavoritesRepo.storageKey] = try! JSONEncoder().encode(remote)

        let announced = expectation(
            forNotification: CloudSync.didApplyRemoteChanges, object: nil
        )
        cloud.simulateExternalChange()
        wait(for: [announced], timeout: 2)

        XCTAssertEqual(FavoritesRepo(defaults: defaults).listAll().map(\.refId), ["stream"])
    }

    func testDisabledSyncIgnoresExternalChanges() {
        cloud.storage[FavoritesRepo.storageKey] = try! JSONEncoder().encode(
            [Favorite(id: UUID(), type: .sound, refId: "ocean", addedAt: Date())]
        )

        cloud.simulateExternalChange()

        let settled = expectation(description: "main queue settled")
        DispatchQueue.main.async { settled.fulfill() }
        wait(for: [settled], timeout: 2)
        XCTAssertTrue(FavoritesRepo(defaults: defaults).listAll().isEmpty)
    }
}
