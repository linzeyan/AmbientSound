import XCTest
@testable import AmbientSound

final class CustomDronesRepoTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!
    private var repo: CustomDronesRepo!

    override func setUp() {
        super.setUp()
        suiteName = "tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        repo = CustomDronesRepo(defaults: defaults)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    func testAddAndListRoundTrips() {
        let drone = repo.add(CustomDrone(rootHz: 98, driftSeconds: 20, brightness: 1.2))

        XCTAssertEqual(repo.listAll(), [drone])
        XCTAssertEqual(repo.byId(drone.id), drone)
    }

    func testListIsOldestFirstSoCardsKeepTheirPlace() {
        let old = repo.add(CustomDrone(createdAt: Date(timeIntervalSince1970: 100)))
        let new = repo.add(CustomDrone(createdAt: Date(timeIntervalSince1970: 200)))

        XCTAssertEqual(repo.listAll().map(\.id), [old.id, new.id])
    }

    func testUpdateReplacesInPlace() {
        var drone = repo.add(CustomDrone(rootHz: 65.4))
        drone.rootHz = 110

        repo.update(drone)

        XCTAssertEqual(repo.byId(drone.id)?.rootHz, 110)
        XCTAssertEqual(repo.listAll().count, 1)
    }

    func testDeleteRemovesTheRecord() {
        let drone = repo.add(CustomDrone())

        repo.delete(id: drone.id)

        XCTAssertTrue(repo.listAll().isEmpty)
    }

    /// A zero drift period divides by zero in the generator and a zero root
    /// renders silence, so neither may reach it — and these records arrive
    /// from cloud sync as well as from the editor.
    func testParametersAreClampedOnWrite() {
        let drone = repo.add(CustomDrone(rootHz: 0, driftSeconds: 0, brightness: 99))

        XCTAssertEqual(drone.rootHz, CustomDrone.rootRange.lowerBound)
        XCTAssertEqual(drone.driftSeconds, CustomDrone.driftRange.lowerBound)
        XCTAssertEqual(drone.brightness, CustomDrone.brightnessRange.upperBound)
    }

    func testParametersAreClampedOnRead() {
        let raw = CustomDrone(id: "raw", name: "raw", glyph: "空",
                              rootHz: 9_000, driftSeconds: -3, brightness: -1,
                              createdAt: Date())
        defaults.saveJSON([raw], forKey: CustomDronesRepo.storageKey)

        let loaded = repo.listAll().first

        XCTAssertEqual(loaded?.rootHz, CustomDrone.rootRange.upperBound)
        XCTAssertEqual(loaded?.driftSeconds, CustomDrone.driftRange.lowerBound)
        XCTAssertEqual(loaded?.brightness, CustomDrone.brightnessRange.lowerBound)
    }

    func testBlankNameAndGlyphFallBackToGeneratedOnes() {
        let drone = repo.add(CustomDrone(name: "  ", glyph: " ", rootHz: 110))

        XCTAssertEqual(drone.name, drone.generatedName)
        XCTAssertEqual(drone.glyph, "空")
    }

    func testSoundDefCarriesTheDroneForTheEngine() {
        let drone = repo.add(CustomDrone(rootHz: 82.4))

        let def = repo.soundDef(id: drone.id)

        XCTAssertEqual(def?.type, .drone)
        XCTAssertEqual(def?.drone, drone)
        XCTAssertNil(def?.fileName)
    }

    /// Every root preset must survive the repo unchanged, or its chip would
    /// appear to do nothing.
    func testRootPresetsAreReachable() {
        for preset in FrequencyPreset.droneRoots {
            XCTAssertTrue(CustomDrone.rootRange.contains(preset.hertz), preset.label)
            let drone = CustomDronesRepo.sanitized(CustomDrone(rootHz: preset.hertz))
            XCTAssertEqual(drone.rootHz, preset.hertz, preset.label)
        }
    }
}
