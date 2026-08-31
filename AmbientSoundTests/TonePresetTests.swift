import XCTest
@testable import AmbientSound

final class TonePresetTests: XCTestCase {
    /// A preset outside the editor's range would be clamped away the moment it
    /// was saved, so the chip would appear to do nothing.
    func testEveryCarrierPresetIsReachable() {
        for preset in TonePreset.carriers {
            XCTAssertTrue(CustomTone.carrierRange.contains(preset.hertz), preset.label)
        }
    }

    func testEveryBeatPresetIsReachable() {
        for preset in TonePreset.beats {
            XCTAssertTrue(CustomTone.beatRange.contains(preset.hertz), preset.label)
        }
    }

    /// A preset that survives a round trip through the repo unchanged is one
    /// the chip's selected-state check will still match afterwards.
    func testPresetsSurviveSanitizationUnchanged() {
        for preset in TonePreset.carriers {
            let tone = CustomTonesRepo.sanitized(
                CustomTone(mode: .pure, carrierHz: preset.hertz)
            )
            XCTAssertEqual(tone.carrierHz, preset.hertz, preset.label)
        }
        for preset in TonePreset.beats {
            let tone = CustomTonesRepo.sanitized(
                CustomTone(mode: .binaural, carrierHz: 200, beatHz: preset.hertz)
            )
            XCTAssertEqual(tone.beatHz, preset.hertz, preset.label)
        }
    }

    func testCarrierLabelsAreBareFrequencies() {
        XCTAssertEqual(TonePreset.carriers.first?.label, "174 Hz")
        XCTAssertEqual(TonePreset.carriers.last?.label, "963 Hz")
    }

    func testBeatLabelsCarryTheirBandName() {
        XCTAssertEqual(TonePreset.beats.first?.label, "Delta 2 Hz")
    }

    func testCarriersAreSortedSoTheChipRowReadsInOrder() {
        XCTAssertEqual(TonePreset.carriers.map(\.hertz),
                       TonePreset.carriers.map(\.hertz).sorted())
        XCTAssertEqual(TonePreset.beats.map(\.hertz),
                       TonePreset.beats.map(\.hertz).sorted())
    }

    /// Duplicates would collide in ForEach, which keys on `id`.
    func testPresetIdsAreUnique() {
        let ids = (TonePreset.carriers + TonePreset.beats).map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count)
    }
}
