import XCTest
@testable import AmbientSound

/// UserDefaults JSON helper round-trips — every repo depends on this codec.
final class UserDefaultsJSONTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        // A path-like suite name (#file) is invalid and silently falls back to
        // the app's standard defaults — that polluted real user data once.
        suiteName = "tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    func testRoundTripsCodableValues() {
        let favorite = Favorite(id: UUID(), type: .sound, refId: "ocean", addedAt: Date())
        defaults.saveJSON([favorite], forKey: "test")
        let loaded = defaults.loadJSON([Favorite].self, forKey: "test")
        XCTAssertEqual(loaded, [favorite])
    }

    func testReturnsNilForMissingKey() {
        XCTAssertNil(defaults.loadJSON([Favorite].self, forKey: "missing"))
    }

    func testReturnsNilForCorruptData() {
        defaults.set(Data("not json".utf8), forKey: "corrupt")
        XCTAssertNil(defaults.loadJSON([Favorite].self, forKey: "corrupt"))
    }
}
