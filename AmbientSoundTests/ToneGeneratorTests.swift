import XCTest
@testable import AmbientSound

/// Verifies the synthesis itself, which no other test can reach: a swapped
/// channel, a wrong step or a discontinuous phase all render fine and simply
/// sound wrong.
final class ToneGeneratorTests: XCTestCase {
    private let sampleRate = 48_000.0

    // MARK: - Frequency

    func testPureToneRendersTheRequestedFrequencyInBothEars() {
        let tone = CustomTone(mode: .pure, carrierHz: 100)

        let (left, right) = render(tone, seconds: 1)

        // Tolerance of one cycle: whether the final wrap lands inside the
        // window is a floating-point coin flip, and irrelevant to the claim.
        XCTAssertEqual(cyclesPerSecond(left), 100, accuracy: 1)
        XCTAssertEqual(cyclesPerSecond(right), 100, accuracy: 1)
    }

    /// The reason binaural exists: 3.2 Hz is below hearing and below what any
    /// transducer reproduces, so it has to appear as the difference between
    /// two audible carriers.
    func testBinauralPutsTheBeatBetweenTheEarsNotInThem() {
        let tone = CustomTone(mode: .binaural, carrierHz: 200, beatHz: 3.2)

        let (left, right) = render(tone, seconds: 4)

        XCTAssertEqual(cyclesPerSecond(left), 198.4, accuracy: 0.3)
        XCTAssertEqual(cyclesPerSecond(right), 201.6, accuracy: 0.3)
        XCTAssertEqual(cyclesPerSecond(right) - cyclesPerSecond(left), 3.2, accuracy: 0.5)
    }

    // MARK: - Isochronic gating

    /// Isochronic keeps one carrier and chops it instead, which is what makes
    /// it work on a speaker where binaural cannot.
    func testIsochronicGatesTheCarrierAtTheBeatRate() {
        let tone = CustomTone(mode: .isochronic, carrierHz: 200, beatHz: 4)

        let (left, right) = render(tone, seconds: 1)

        XCTAssertEqual(left, right, "isochronic must stay identical in both ears")
        // 50 % duty with 8 % edges: silent for the last ~40 % of each period.
        let silent = left.filter { $0 == 0 }.count
        XCTAssertEqual(Double(silent) / Double(left.count), 0.42, accuracy: 0.02)
    }

    func testGateHasNoDiscontinuityThatWouldClick() {
        // Sampling the envelope itself: a square wave would jump 1.0 here.
        let steps = 10_000
        var previous = ToneGenerator.isochronicGate(0)
        for step in 1...steps {
            let value = ToneGenerator.isochronicGate(Double(step) / Double(steps))
            XCTAssertLessThan(abs(value - previous), 0.01)
            previous = value
        }
    }

    func testUngatedModesNeverSilenceTheCarrier() {
        for mode in [ToneMode.pure, .binaural] {
            let (left, _) = render(CustomTone(mode: mode, carrierHz: 200, beatHz: 4), seconds: 1)

            XCTAssertGreaterThan(left.map(abs).max() ?? 0, 0.99, "\(mode)")
            // dropFirst: phase starts at 0, so sample 0 is sin(0) by
            // construction — not a gap in the carrier.
            XCTAssertEqual(left.dropFirst().filter { $0 == 0 }.count, 0, "\(mode)")
        }
    }

    // MARK: - Continuity

    /// The whole reason tones are synthesized instead of looped: phase never
    /// jumps, so there is no seam to click at.
    func testPhaseStaysContinuousAcrossRenderBlocks() {
        var generator = ToneGenerator(tone: CustomTone(carrierHz: 1000), sampleRate: sampleRate)
        // A 1 kHz sine at 48 kHz moves at most ~0.131 per sample.
        let maxStep = 2 * Double.pi * 1000 / sampleRate

        var previous = generator.nextFrame().left
        for _ in 0..<Int(sampleRate) {
            let sample = generator.nextFrame().left
            XCTAssertLessThan(abs(sample - previous), Float(maxStep) * 1.01)
            previous = sample
        }
    }

    func testOutputStaysWithinFullScale() {
        let (left, right) = render(CustomTone(mode: .binaural, carrierHz: 440, beatHz: 8), seconds: 1)

        XCTAssertLessThanOrEqual((left + right).map(abs).max() ?? 0, 1.0)
    }

    // MARK: - Helpers

    private func render(_ tone: CustomTone, seconds: Double) -> (left: [Float], right: [Float]) {
        var generator = ToneGenerator(tone: tone, sampleRate: sampleRate)
        var left: [Float] = []
        var right: [Float] = []
        for _ in 0..<Int(sampleRate * seconds) {
            let frame = generator.nextFrame()
            left.append(frame.left)
            right.append(frame.right)
        }
        return (left, right)
    }

    /// Counts rising zero crossings, which for a sine is its frequency.
    /// Gated samples sit exactly at 0, so the strict `>` on the previous
    /// sample keeps a silent stretch from registering as crossings.
    private func cyclesPerSecond(_ samples: [Float]) -> Double {
        var crossings = 0
        for index in 1..<samples.count where samples[index - 1] < 0 && samples[index] >= 0 {
            crossings += 1
        }
        return Double(crossings) / (Double(samples.count) / sampleRate)
    }
}
