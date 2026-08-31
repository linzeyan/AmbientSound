import XCTest
@testable import AmbientSound

final class CustomTonesRepoTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!
    private var repo: CustomTonesRepo!

    override func setUp() {
        super.setUp()
        suiteName = "tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        repo = CustomTonesRepo(defaults: defaults)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    func testAddAndListRoundTrips() {
        let tone = repo.add(CustomTone(mode: .binaural, carrierHz: 200, beatHz: 3.2))

        XCTAssertEqual(repo.listAll(), [tone])
        XCTAssertEqual(repo.byId(tone.id), tone)
    }

    func testListIsOldestFirstSoCardsKeepTheirPlace() {
        let old = repo.add(CustomTone(carrierHz: 100, createdAt: Date(timeIntervalSince1970: 100)))
        let new = repo.add(CustomTone(carrierHz: 300, createdAt: Date(timeIntervalSince1970: 200)))

        XCTAssertEqual(repo.listAll().map(\.id), [old.id, new.id])
    }

    func testUpdateReplacesInPlace() {
        var tone = repo.add(CustomTone(carrierHz: 100))
        tone.carrierHz = 528

        repo.update(tone)

        XCTAssertEqual(repo.byId(tone.id)?.carrierHz, 528)
        XCTAssertEqual(repo.listAll().count, 1)
    }

    func testDeleteRemovesTheRecord() {
        let tone = repo.add(CustomTone(carrierHz: 100))

        repo.delete(id: tone.id)

        XCTAssertTrue(repo.listAll().isEmpty)
    }

    /// Out-of-range values reaching the render block would be silence at best,
    /// and these records arrive from cloud sync as well as from the editor.
    func testFrequenciesAreClampedOnWrite() {
        let tone = repo.add(CustomTone(mode: .isochronic, carrierHz: 40_000, beatHz: 0))

        XCTAssertEqual(tone.carrierHz, CustomTone.carrierRange.upperBound)
        XCTAssertEqual(tone.beatHz, CustomTone.beatRange.lowerBound)
    }

    /// A record written by an older/newer build straight into UserDefaults
    /// never reaches a caller unclamped.
    func testFrequenciesAreClampedOnRead() {
        let raw = CustomTone(id: "raw", name: "raw", glyph: "音", mode: .pure,
                             carrierHz: -5, beatHz: 999, createdAt: Date())
        defaults.saveJSON([raw], forKey: CustomTonesRepo.storageKey)

        let loaded = repo.listAll().first

        XCTAssertEqual(loaded?.carrierHz, CustomTone.carrierRange.lowerBound)
        XCTAssertEqual(loaded?.beatHz, CustomTone.beatRange.upperBound)
    }

    func testBlankNameAndGlyphFallBackToGeneratedOnes() {
        let tone = repo.add(CustomTone(id: "blank", name: "   ", glyph: " ", mode: .binaural,
                                       carrierHz: 200, beatHz: 4, createdAt: Date()))

        XCTAssertEqual(tone.name, tone.generatedName)
        XCTAssertEqual(tone.glyph, ToneMode.binaural.defaultGlyph)
    }

    func testSoundDefCarriesTheToneForTheEngine() {
        let tone = repo.add(CustomTone(mode: .isochronic, carrierHz: 200, beatHz: 3.2))

        let def = repo.soundDef(id: tone.id)

        XCTAssertEqual(def?.type, .tone)
        XCTAssertEqual(def?.tone, tone)
        XCTAssertNil(def?.fileName)
    }
}

final class CustomToneTests: XCTestCase {
    /// The whole point of binaural: the beat is the difference between the
    /// ears, so a sub-audible rate rides on an audible carrier.
    func testBinauralSplitsTheBeatAcrossTheEars() {
        let tone = CustomTone(mode: .binaural, carrierHz: 200, beatHz: 3.2)

        let (left, right) = tone.channelFrequencies

        XCTAssertEqual(right - left, 3.2, accuracy: 0.0001)
        XCTAssertEqual((left + right) / 2, 200, accuracy: 0.0001)
    }

    func testNonBinauralModesSendTheSameCarrierToBothEars() {
        for mode in [ToneMode.pure, .isochronic] {
            let tone = CustomTone(mode: mode, carrierHz: 100, beatHz: 10)

            let (left, right) = tone.channelFrequencies

            XCTAssertEqual(left, 100, "\(mode)")
            XCTAssertEqual(right, 100, "\(mode)")
        }
    }

    /// A beat wider than the carrier would otherwise drive the low ear to or
    /// below 0 Hz, which renders as DC rather than a tone.
    func testBinauralNeverDrivesAnEarToZeroHz() {
        let tone = CustomTone(mode: .binaural, carrierHz: 20, beatHz: 40)

        XCTAssertGreaterThan(tone.channelFrequencies.left, 0)
    }

    func testGeneratedNameDropsTrailingZeros() {
        XCTAssertEqual(CustomTone(carrierHz: 100).generatedName, "100 Hz")
        XCTAssertTrue(CustomTone(mode: .binaural, carrierHz: 200, beatHz: 3.2)
            .generatedName.hasPrefix("200 Hz 3.2 Hz"))
    }
}
