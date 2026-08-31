import AVFoundation

/// The looping PCM buffers behind the white/pink/brown cards.
///
/// Unlike a tone or a pad these are looped rather than synthesized live: noise
/// has no period to line up, so a long enough buffer repeats without anyone
/// hearing where it joins, and looping costs nothing on the audio thread.
enum NoiseBuffer {
    /// White (flat), pink (-3 dB/oct, Paul Kellet filter), brown (integrated
    /// white). Pink and brown are correlated signals, so their buffer is
    /// longer than white needs and the loop seam is crossfaded to avoid a
    /// click every pass.
    static func make(soundId: String, duration: TimeInterval) -> AVAudioPCMBuffer? {
        let sampleRate = 44_100.0
        let frameCount = AVAudioFrameCount(duration * sampleRate)
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else {
            return nil
        }
        buffer.frameLength = frameCount
        let frames = Int(frameCount)
        // Uncorrelated white noise loops cleanly; pink/brown carry state
        // across samples, so generate an extra tail and crossfade it into the
        // buffer head — the last generated sample then flows into the blended
        // head without a step.
        let seam = soundId == "white" ? 0 : 2048
        for channel in 0..<Int(format.channelCount) {
            guard let samples = buffer.floatChannelData?[channel] else { continue }
            var b0: Float = 0, b1: Float = 0, b2: Float = 0
            var last: Float = 0
            func next() -> Float {
                let white = Float.random(in: -1...1)
                switch soundId {
                case "pink":
                    // Paul Kellet's economy filter; ~0.11 gain keeps peaks < 1.
                    b0 = 0.99765 * b0 + white * 0.0990460
                    b1 = 0.96300 * b1 + white * 0.2965164
                    b2 = 0.57000 * b2 + white * 1.0526913
                    return (b0 + b1 + b2 + white * 0.1848) * 0.11
                case "brown":
                    // Leaky integrator random walk; gain restores audible level.
                    last = (last + 0.02 * white) / 1.02
                    return last * 3.5
                default:
                    return white
                }
            }
            for frame in 0..<frames {
                samples[frame] = next()
            }
            for frame in 0..<seam {
                let progress = Float(frame) / Float(seam)
                samples[frame] = next() * (1 - progress) + samples[frame] * progress
            }
        }
        return buffer
    }
}
