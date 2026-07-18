import XCTest
@testable import AmbientSound

final class MixesRepoTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!
    private var repo: MixesRepo!

    override func setUp() {
        super.setUp()
        suiteName = "tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        repo = MixesRepo(defaults: defaults)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    func testAddAndListRoundTrip() {
        let mix = repo.add(name: "睡前", tracks: [
            .init(soundId: "rain", volume: 0.6),
            .init(soundId: "ocean", volume: 0.3),
        ])

        XCTAssertEqual(repo.listAll(), [mix])
        XCTAssertEqual(repo.byId(mix.id)?.tracks.map(\.soundId), ["rain", "ocean"])
    }

    func testAddClampsNameAndVolume() {
        // Mix data round-trips through iCloud KVS, so bounds are enforced at
        // the write layer, not just in the UI.
        let mix = repo.add(name: String(repeating: "夜", count: 80), tracks: [
            .init(soundId: "rain", volume: 7),
            .init(soundId: "ocean", volume: -1),
        ])

        XCTAssertEqual(mix.name.count, MixesRepo.maxNameLength)
        XCTAssertEqual(mix.tracks.map(\.volume), [1, 0])
    }

    func testUpdateReplacesTracksAndBumpsUpdatedAt() {
        var mix = repo.add(name: "睡前", tracks: [.init(soundId: "rain", volume: 0.6)])
        usleep(5_000)
        mix.name = "冥想"
        mix.tracks = [.init(soundId: "zen-bell", volume: 0.8)]

        repo.update(mix)

        let stored = repo.byId(mix.id)
        XCTAssertEqual(stored?.name, "冥想")
        XCTAssertEqual(stored?.tracks.map(\.soundId), ["zen-bell"])
        XCTAssertGreaterThan(stored!.updatedAt, stored!.createdAt)
    }

    func testDeleteRemovesMix() {
        let mix = repo.add(name: "睡前", tracks: [.init(soundId: "rain", volume: 0.6)])

        repo.delete(id: mix.id)

        XCTAssertTrue(repo.listAll().isEmpty)
    }

    func testMergeMixesKeepsNewestEditPerId() {
        let old = SavedMix(id: "1", name: "old", tracks: [],
                           createdAt: Date(timeIntervalSince1970: 0),
                           updatedAt: Date(timeIntervalSince1970: 10))
        let newer = SavedMix(id: "1", name: "renamed", tracks: [],
                             createdAt: Date(timeIntervalSince1970: 0),
                             updatedAt: Date(timeIntervalSince1970: 20))
        let other = SavedMix(id: "2", name: "other", tracks: [],
                             createdAt: Date(timeIntervalSince1970: 5),
                             updatedAt: Date(timeIntervalSince1970: 5))

        let merged = CloudSync.mergeMixes([old, other], [newer])

        XCTAssertEqual(merged.count, 2)
        XCTAssertEqual(merged.first { $0.id == "1" }?.name, "renamed")
    }
}
