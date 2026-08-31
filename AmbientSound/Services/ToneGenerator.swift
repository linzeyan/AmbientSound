import Foundation

/// Produces the samples for a `CustomTone`, one stereo frame at a time.
///
/// Separate from AudioEngine so the synthesis can be verified without an audio
/// device. This is the one part of the app whose bugs are never crashes — a
/// swapped channel or a drifting phase only ever shows up as "that doesn't
/// sound right", which is exactly the kind of thing a test should catch.
///
/// Every method runs on the real-time audio thread: no allocation, no locks,
/// no ARC traffic. The struct holds only Doubles, so a mutating call is a few
/// register operations.
struct ToneGenerator: SampleGenerator {
    private let leftStep: Double
    private let rightStep: Double
    /// Radians-free: the gate phase runs 0..<1 over one beat period. Zero
    /// means "no gate", which is how .pure and .binaural switch it off.
    private let gateStep: Double

    private var leftPhase = 0.0
    private var rightPhase = 0.0
    private var gatePhase = 0.0

    init(tone: CustomTone, sampleRate: Double) {
        let (leftHz, rightHz) = tone.channelFrequencies
        leftStep = 2 * .pi * leftHz / sampleRate
        rightStep = 2 * .pi * rightHz / sampleRate
        gateStep = tone.mode == .isochronic ? tone.beatHz / sampleRate : 0
    }

    /// Advances by exactly one sample. Because phase only ever moves forward
    /// by a fixed step, the seam clicks that a looping PCM buffer would suffer
    /// (its length rarely divides the period) cannot occur here.
    mutating func nextFrame() -> (left: Float, right: Float) {
        let gate = gateStep > 0 ? Float(Self.isochronicGate(gatePhase)) : 1
        let frame = (Float(sin(leftPhase)) * gate, Float(sin(rightPhase)) * gate)
        leftPhase = (leftPhase + leftStep).truncatingRemainder(dividingBy: 2 * .pi)
        rightPhase = (rightPhase + rightStep).truncatingRemainder(dividingBy: 2 * .pi)
        gatePhase = (gatePhase + gateStep).truncatingRemainder(dividingBy: 1)
        return frame
    }

    /// Amplitude envelope over one isochronic beat period, `phase` in 0..<1.
    ///
    /// 50 % duty with raised-cosine edges. A hard square wave clicks on every
    /// transition (the discontinuity is broadband), while a plain sine AM
    /// ramps so gently that the result stops being heard as a discrete pulse —
    /// which is the entire point of an isochronic tone. 8 % edges are the
    /// usual compromise between the two.
    @inline(__always)
    static func isochronicGate(_ phase: Double) -> Double {
        let edge = 0.08
        switch phase {
        case ..<edge:
            return 0.5 - 0.5 * cos(.pi * phase / edge)
        case ..<0.5:
            return 1
        case ..<(0.5 + edge):
            return 0.5 + 0.5 * cos(.pi * (phase - 0.5) / edge)
        default:
            return 0
        }
    }
}
