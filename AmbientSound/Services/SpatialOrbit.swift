import Foundation

/// Where one voice sits in its slow circle around the listener, for the
/// spatial ("8D") effect.
///
/// The left-right position of something moving in a circle at constant speed
/// *is* a sine of time, so the curve is not merely a convenient smooth shape —
/// it is what an orbit projects onto the axis a stereo field can represent.
///
/// Phase is carried rather than derived from the clock so that changing the
/// period mid-playback alters the speed only. Recomputing the angle from
/// absolute time would jump the voice to a new position the moment the user
/// moved the slider.
struct SpatialOrbit {
    private var phase: Double
    private let rate: Double

    /// Seeded from the sound's id, so a saved mix always spreads out the same
    /// way. Deliberately not `hashValue`: Swift seeds that per process, which
    /// would re-scatter the mix on every launch.
    ///
    /// Voices must not share a phase — the whole mix would slide left and
    /// right as one block, which reads as a stereo wobble rather than a
    /// space — nor a rate, or they would hold their starting spread forever
    /// instead of drifting past each other.
    init(id: String) {
        var hash: UInt64 = 5381
        for byte in id.utf8 {
            hash = hash &* 33 &+ UInt64(byte)
        }
        phase = Double(hash % 997) / 997 * 2 * .pi
        rate = 0.8 + Double((hash / 997) % 401) / 1000
    }

    /// Advances the orbit and returns the pan it now sits at. `period` is the
    /// seconds a nominal voice takes to come back around; `depth` is how far
    /// off-centre the swing reaches.
    mutating func advance(seconds: Double, period: Double, depth: Float) -> Float {
        phase += 2 * .pi * seconds * rate / period
        if phase > 2 * .pi {
            phase -= 2 * .pi
        }
        return depth * Float(sin(phase))
    }
}
