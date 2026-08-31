import XCTest
@testable import AmbientSound

final class CustomShepardsRepoTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!
    private var repo: CustomShepardsRepo!

    override func setUp() {
        super.setUp()
        suiteName = "tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        repo = CustomShepardsRepo(defaults: defaults)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    func testAddAndListRoundTrips() {
        let shepard = repo.add(CustomShepard(paceSeconds: 20, lowestHz: 40))

        XCTAssertEqual(repo.listAll(), [shepard])
        XCTAssertEqual(repo.byId(shepard.id), shepard)
    }

    func testListIsOldestFirstSoCardsKeepTheirPlace() {
        let old = repo.add(CustomShepard(createdAt: Date(timeIntervalSince1970: 100)))
        let new = repo.add(CustomShepard(createdAt: Date(timeIntervalSince1970: 200)))

        XCTAssertEqual(repo.listAll().map(\.id), [old.id, new.id])
    }

    func testUpdateReplacesInPlace() {
        var shepard = repo.add(CustomShepard(paceSeconds: 15))
        shepard.paceSeconds = 30

        repo.update(shepard)

        XCTAssertEqual(repo.byId(shepard.id)?.paceSeconds, 30)
        XCTAssertEqual(repo.listAll().count, 1)
    }

    func testDeleteRemovesTheRecord() {
        let shepard = repo.add(CustomShepard())

        repo.delete(id: shepard.id)

        XCTAssertTrue(repo.listAll().isEmpty)
    }

    /// A zero pace divides by zero in the generator and a zero root collapses
    /// the window onto silence, so neither may reach it — and these records
    /// arrive from cloud sync as well as from the editor.
    func testParametersAreClampedOnWrite() {
        let shepard = repo.add(CustomShepard(paceSeconds: 0, lowestHz: 9_000))

        XCTAssertEqual(shepard.paceSeconds, CustomShepard.paceRange.lowerBound)
        XCTAssertEqual(shepard.lowestHz, CustomShepard.lowestRange.upperBound)
    }

    func testParametersAreClampedOnRead() {
        let raw = CustomShepard(id: "raw", name: "raw", glyph: "降",
                                paceSeconds: 900, lowestHz: -5,
                                createdAt: Date())
        defaults.saveJSON([raw], forKey: CustomShepardsRepo.storageKey)

        let loaded = repo.listAll().first

        XCTAssertEqual(loaded?.paceSeconds, CustomShepard.paceRange.upperBound)
        XCTAssertEqual(loaded?.lowestHz, CustomShepard.lowestRange.lowerBound)
    }

    func testBlankNameAndGlyphFallBackToGeneratedOnes() {
        let shepard = repo.add(CustomShepard(name: "  ", glyph: " ", paceSeconds: 20))

        XCTAssertEqual(shepard.name, shepard.generatedName)
        XCTAssertEqual(shepard.glyph, "降")
    }

    func testSoundDefCarriesTheShepardForTheEngine() {
        let shepard = repo.add(CustomShepard(paceSeconds: 12))

        let def = repo.soundDef(id: shepard.id)

        XCTAssertEqual(def?.type, .shepard)
        XCTAssertEqual(def?.shepard, shepard)
        XCTAssertNil(def?.fileName)
    }
}
