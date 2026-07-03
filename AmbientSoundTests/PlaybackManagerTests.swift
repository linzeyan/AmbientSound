import XCTest
@testable import AmbientSound

final class RecentsRepoTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!
    private var repo: RecentsRepo!

    override func setUp() {
        super.setUp()
        // A path-like suite name (#file) is invalid and silently falls back to
        // the app's standard defaults — that polluted real user data once.
        suiteName = "tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        repo = RecentsRepo(defaults: defaults)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    func testPushRecordsPlayNewestFirst() {
        repo.push(type: .sound, refId: "ocean")
        usleep(5_000)
        repo.push(type: .sound, refId: "rain")
        let list = repo.listRecent()
        XCTAssertEqual(list.count, 2)
        XCTAssertEqual(list[0].refId, "rain")
        XCTAssertEqual(list[1].refId, "ocean")
    }

    func testLegacyStoryEntriesAreHidden() {
        // 夜讀 was removed; entries from older versions must not surface.
        repo.push(type: .story, refId: "seaside-walk")
        XCTAssertTrue(repo.listRecent().isEmpty)
    }

    func testTruncatesBeyondMaxRecents() {
        // The 我的 page shows a bounded history; unbounded growth is a bug.
        for i in 0..<(RecentsRepo.maxRecents + 5) {
            repo.push(type: .sound, refId: "s-\(i)")
        }
        let list = repo.listRecent()
        XCTAssertEqual(list.count, RecentsRepo.maxRecents)
        XCTAssertEqual(list.first?.refId, "s-\(RecentsRepo.maxRecents + 4)")
    }

    func testPushingSameRefIdMovesToTopWithoutDuplicates() {
        repo.push(type: .sound, refId: "ocean")
        repo.push(type: .sound, refId: "rain")
        repo.push(type: .sound, refId: "ocean")
        let list = repo.listRecent()
        XCTAssertEqual(list.count, 2)
        XCTAssertEqual(list.first?.refId, "ocean")
    }

    func testClearEmptiesHistory() {
        repo.push(type: .sound, refId: "ocean")
        repo.clear()
        XCTAssertTrue(repo.listRecent().isEmpty)
    }
}
