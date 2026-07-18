import XCTest
@testable import AmbientSound

final class FavoritesRepoTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!
    private var repo: FavoritesRepo!

    override func setUp() {
        super.setUp()
        // A path-like suite name (#file) is invalid and silently falls back to
        // the app's standard defaults — that polluted real user data once.
        suiteName = "tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        repo = FavoritesRepo(defaults: defaults)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    func testAddAndListAllRoundTrip() {
        repo.add(type: .sound, refId: "ocean")
        let all = repo.listAll()
        XCTAssertEqual(all.count, 1)
        XCTAssertEqual(all.first?.type, .sound)
        XCTAssertEqual(all.first?.refId, "ocean")
    }

    func testPersistsAcrossRepoInstances() {
        // Favorites must survive relaunch — this was broken before, when
        // Sound.id was a fresh UUID every launch.
        repo.add(type: .sound, refId: "rain")
        let reloaded = FavoritesRepo(defaults: defaults)
        XCTAssertTrue(reloaded.isFavorite(type: .sound, refId: "rain"))
    }

    func testRemoveDeletesById() {
        let favorite = repo.add(type: .sound, refId: "ocean")
        repo.remove(id: favorite.id)
        XCTAssertTrue(repo.listAll().isEmpty)
    }

    func testIsFavoriteMatchesTypeAndRef() {
        repo.add(type: .sound, refId: "rain")
        XCTAssertTrue(repo.isFavorite(type: .sound, refId: "rain"))
        XCTAssertFalse(repo.isFavorite(type: .sound, refId: "ocean"))
        XCTAssertFalse(repo.isFavorite(type: .story, refId: "rain"))
    }

    func testLegacyStoryFavoritesAreHidden() {
        // 夜讀 was removed; favorites from older versions must not surface.
        repo.add(type: .sound, refId: "ocean")
        repo.add(type: .story, refId: "seaside-walk")
        let all = repo.listAll()
        XCTAssertEqual(all.count, 1)
        XCTAssertEqual(all.first?.refId, "ocean")
    }

    func testMixFavoritesAreListed() {
        // Saved mixer combinations are favoritable alongside sounds.
        repo.add(type: .mix, refId: "mix-1")
        XCTAssertEqual(repo.listAll().map(\.refId), ["mix-1"])
        XCTAssertTrue(repo.isFavorite(type: .mix, refId: "mix-1"))
    }

    func testListAllSortsNewestFirst() {
        repo.add(type: .sound, refId: "a")
        usleep(5_000)
        repo.add(type: .sound, refId: "b")
        let all = repo.listAll()
        XCTAssertEqual(all.map(\.refId), ["b", "a"])
    }
}
