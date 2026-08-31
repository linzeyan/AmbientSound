import Foundation

/// A real-time sample source.
///
/// Conformers run inside an AVAudioSourceNode render block on the audio
/// thread, where the rules are absolute: no allocation, no locks, no ARC
/// traffic, no syscalls. In practice that means plain structs of Floats, and
/// never Swift's `random` APIs — `Float.random(in:)` goes through arc4random,
/// which is a syscall and can block long enough to drop a buffer.
protocol SampleGenerator {
    mutating func nextFrame() -> (left: Float, right: Float)
}
