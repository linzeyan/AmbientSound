import XCTest
@testable import AmbientSound

final class FrequencyPresetTests: XCTestCase {
    /// A preset outside the editor's range would be clamped away the moment it
    /// was saved, so the chip would appear to do nothing.
    func testEveryCarrierPresetIsReachable() {
        for preset in FrequencyPreset.carriers {
            XCTAssertTrue(CustomTone.carrierRange.contains(preset.hertz), preset.label)
        }
    }

    func testEveryBeatPresetIsReachable() {
        for preset in FrequencyPreset.beats {
            XCTAssertTrue(CustomTone.beatRange.contains(preset.hertz), preset.label)
        }
    }

    /// A preset that survives a round trip through the repo unchanged is one
    /// the chip's selected-state check will still match afterwards.
    func testPresetsSurviveSanitizationUnchanged() {
        for preset in FrequencyPreset.carriers {
            let tone = CustomTonesRepo.sanitized(
                CustomTone(mode: .pure, carrierHz: preset.hertz)
            )
            XCTAssertEqual(tone.carrierHz, preset.hertz, preset.label)
        }
        for preset in FrequencyPreset.beats {
            let tone = CustomTonesRepo.sanitized(
                CustomTone(mode: .binaural, carrierHz: 200, beatHz: preset.hertz)
            )
            XCTAssertEqual(tone.beatHz, preset.hertz, preset.label)
        }
    }

    func testCarrierLabelsAreBareFrequencies() {
        XCTAssertEqual(FrequencyPreset.carriers.first?.label, "174 Hz")
        XCTAssertEqual(FrequencyPreset.carriers.last?.label, "963 Hz")
    }

    func testBeatLabelsCarryTheirBandName() {
        XCTAssertEqual(FrequencyPreset.beats.first?.label, "Delta 2 Hz")
    }

    func testCarriersAreSortedSoTheChipRowReadsInOrder() {
        XCTAssertEqual(FrequencyPreset.carriers.map(\.hertz),
                       FrequencyPreset.carriers.map(\.hertz).sorted())
        XCTAssertEqual(FrequencyPreset.beats.map(\.hertz),
                       FrequencyPreset.beats.map(\.hertz).sorted())
    }

    /// Duplicates would collide in ForEach, which keys on `id`.
    func testPresetIdsAreUnique() {
        let ids = (FrequencyPreset.carriers + FrequencyPreset.beats).map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count)
    }
}
