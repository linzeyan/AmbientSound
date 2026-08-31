import XCTest
@testable import AmbientSound

/// Builtin sound catalog invariants (mirrors moonseal builtinSounds.test.ts).
/// Ids are persisted in favorites/recents/stories, so they must stay stable.
final class SoundDefTests: XCTestCase {

    func testExposesEighteenSoundDefinitions() {
        XCTAssertEqual(SoundDef.builtin.count, 18)
    }

    func testHasAllExpectedSoundIds() {
        let ids = SoundDef.builtin.map(\.id).sorted()
        XCTAssertEqual(ids, [
            "birds", "book-page", "brown", "clock", "crickets", "dripping-water",
            "drone", "fireplace", "hair-dryer", "keyboard", "ocean", "pink",
            "rain", "stream", "thunder", "white", "wind", "zen-bell",
        ])
    }

    func testMarksNoiseColorsAsSynthAndOthersAsFile() {
        XCTAssertEqual(SoundDef.byId("white")?.type, .synth)
        XCTAssertEqual(SoundDef.byId("pink")?.type, .synth)
        XCTAssertEqual(SoundDef.byId("brown")?.type, .synth)
        XCTAssertEqual(SoundDef.byId("ocean")?.type, .file)
    }

    func testReturnsNilForUnknownId() {
        XCTAssertNil(SoundDef.byId("does-not-exist"))
    }

    func testEveryFileSoundHasABundledResource() {
        for sound in SoundDef.builtin where sound.type == .file {
            let fileName = sound.fileName
            XCTAssertNotNil(fileName, "\(sound.id) is missing a fileName")
            XCTAssertNotNil(
                Bundle.main.url(forResource: fileName, withExtension: "mp3"),
                "\(sound.id) has no bundled mp3"
            )
        }
    }
}
