import AVFoundation
import Foundation

/// The single AVFoundation touchpoint, mirroring moonseal's rule that
/// `lib/audio/` is the only place allowed to import Tone.js. Stores talk to
/// this class; views never do.
///
/// Buffers are decoded lazily on first play and released on stop: the bundled
/// loops are 66-90 s long, so keeping all eight decoded (~200 MB PCM) resident
/// is not acceptable on iOS.
final class AudioEngine {
    static let defaultVolume: Float = 0.7
    /// A full-scale sine concentrates all its energy in one bin, so it reads
    /// far louder — and far more piercing — than broadband noise at the same
    /// nominal level. Tones start lower; the slider still reaches 1.0.
    static let toneDefaultVolume: Float = 0.3
    static let fadeInSec: TimeInterval = 1.0
    static let fadeOutSec: TimeInterval = 0.5

    /// A pad spreads its energy over five partials, so it needs less taming
    /// than a bare sine but more than broadband noise.
    static let droneDefaultVolume: Float = 0.5

    static func defaultVolume(for type: SoundType) -> Float {
        switch type {
        case .tone: return toneDefaultVolume
        case .drone: return droneDefaultVolume
        case .file, .synth: return defaultVolume
        }
    }

    /// Serializes all engine/node mutations; AVAudioEngine is not thread-safe.
    private let queue = DispatchQueue(label: "com.ambientsound.audio-engine")

    private let engine = AVAudioEngine()
    private let masterMixer = AVAudioMixerNode()

    private struct Track {
        /// An AVAudioPlayerNode for buffered sounds, an AVAudioSourceNode for
        /// live synthesis. AVAudioMixing is everything the volume ramp needs
        /// from either, so the ramp code stays type-agnostic; only the two
        /// places that must schedule or stop a buffer downcast.
        let node: AVAudioNode & AVAudioMixing
        var rampGeneration = 0
    }
    private var tracks: [String: Track] = [:]

    /// Reported on the main queue.
    var onError: ((String) -> Void)?
    /// Fired on the main queue when the active output route disappears
    /// (e.g. headphones unplugged).
    var onRouteDisconnect: (() -> Void)?

    init() {
        setUpSession()
        engine.attach(masterMixer)
        engine.connect(masterMixer, to: engine.mainMixerNode, format: nil)
        observeInterruptions()
        observeRouteChanges()
    }

    // MARK: - Session

    private func setUpSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.allowBluetoothA2DP])
            try session.setActive(true)
        } catch {
            reportError("無法啟動音訊：%@".localized(error.localizedDescription))
        }
    }

    private func observeInterruptions() {
        NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self,
                  let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            if type == .ended {
                let options = (notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt)
                    .map(AVAudioSession.InterruptionOptions.init(rawValue:)) ?? []
                if options.contains(.shouldResume) {
                    self.queue.async { self.resumeAfterInterruption() }
                }
            }
        }
    }

    /// A call/alarm stops the engine; restarting it is not enough — the
    /// player nodes must be told to play again (their looping buffers stay
    /// scheduled). Source nodes resume on their own once the engine runs.
    private func resumeAfterInterruption() {
        startEngineIfNeeded()
        guard engine.isRunning else { return }
        for track in tracks.values {
            (track.node as? AVAudioPlayerNode)?.play()
        }
    }

    private func observeRouteChanges() {
        NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let raw = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  let reason = AVAudioSession.RouteChangeReason(rawValue: raw) else { return }
            if reason == .oldDeviceUnavailable {
                self?.onRouteDisconnect?()
            }
        }
    }

    // MARK: - Playback

    func playTrack(_ sound: SoundDef, volume: Float, fadeInSec: TimeInterval = AudioEngine.fadeInSec) {
        queue.async { [self] in
            startTrackLocked(sound, volume: volume, fadeInSec: fadeInSec)
        }
    }

    /// `completion` runs on the main queue once the fade has finished and the
    /// node is detached — the only safe point at which the same id may be
    /// started again (see AudioStore.restartIfPlaying).
    func stopTrack(_ id: String,
                   fadeSec: TimeInterval = AudioEngine.fadeOutSec,
                   completion: (() -> Void)? = nil) {
        queue.async { [self] in
            stopTrackLocked(id, fadeSec: fadeSec, completion: completion)
        }
    }

    func stopAll(fadeSec: TimeInterval = AudioEngine.fadeOutSec) {
        queue.async { [self] in
            for id in Array(tracks.keys) {
                stopTrackLocked(id, fadeSec: fadeSec)
            }
        }
    }

    func setVolume(_ id: String, _ volume: Float) {
        queue.async { self.setVolumeLocked(id, volume) }
    }

    func setMasterVolume(_ volume: Float) {
        queue.async { self.masterMixer.volume = volume }
    }

    /// Sleep-timer fade: every main track ramps to silence but keeps playing
    /// (and keeps its state) until the timer's final stopAll fires.
    func masterFadeOut(_ fadeOutSec: TimeInterval) {
        queue.async { [self] in
            for id in Array(tracks.keys) {
                ramp(id, to: 0, duration: fadeOutSec)
            }
        }
    }

    // MARK: - Internals (all run on `queue`)

    private func startTrackLocked(_ sound: SoundDef, volume: Float, fadeInSec: TimeInterval) {
        guard tracks[sound.id] == nil else {
            setVolumeLocked(sound.id, volume)
            return
        }

        let node: AVAudioNode & AVAudioMixing
        let format: AVAudioFormat
        // Only buffered sounds carry one; a generated sound renders straight
        // into the output and has nothing to schedule.
        var buffer: AVAudioPCMBuffer?

        if let synthFormat = makeSynthFormat(),
           let source = makeSourceNode(for: sound, format: synthFormat) {
            format = synthFormat
            node = source
        } else {
            guard let loaded = loadBuffer(for: sound) else {
                reportError("無法載入音效：%@".localized(sound.name.localized))
                return
            }
            buffer = loaded
            format = loaded.format
            node = AVAudioPlayerNode()
        }

        engine.attach(node)
        engine.connect(node, to: masterMixer, format: format)
        startEngineIfNeeded()
        guard engine.isRunning else {
            engine.detach(node)
            return
        }

        node.volume = 0
        if let player = node as? AVAudioPlayerNode, let buffer {
            player.scheduleBuffer(buffer, at: nil, options: .loops)
            player.play()
        }
        tracks[sound.id] = Track(node: node)
        ramp(sound.id, to: volume, duration: fadeInSec)
    }

    private func stopTrackLocked(_ id: String,
                                 fadeSec: TimeInterval,
                                 completion: (() -> Void)? = nil) {
        guard tracks[id] != nil else {
            // Nothing to fade: the caller's follow-up still has to run.
            completion.map { DispatchQueue.main.async(execute: $0) }
            return
        }
        ramp(id, to: 0, duration: fadeSec) { [self] in
            guard let track = tracks.removeValue(forKey: id) else { return }
            (track.node as? AVAudioPlayerNode)?.stop()
            engine.detach(track.node)
            stopEngineIfIdle()
            completion.map { DispatchQueue.main.async(execute: $0) }
        }
    }

    private func setVolumeLocked(_ id: String, _ volume: Float) {
        guard var track = tracks[id] else { return }
        track.rampGeneration += 1 // cancel any in-flight ramp
        tracks[id] = track
        track.node.volume = volume
    }

    /// Stepped volume ramp. The generation counter cancels a ramp when a new
    /// ramp or a direct setVolume supersedes it (otherwise a fade-out racing a
    /// replay would fight over player.volume).
    private func ramp(_ id: String, to target: Float, duration: TimeInterval, completion: (() -> Void)? = nil) {
        guard var track = tracks[id] else { return }
        track.rampGeneration += 1
        tracks[id] = track
        let generation = track.rampGeneration

        let steps = max(1, Int(duration * 30))
        let start = track.node.volume
        let stepDuration = duration / Double(steps)

        func scheduleStep(_ step: Int) {
            queue.asyncAfter(deadline: .now() + stepDuration) { [self] in
                guard let current = tracks[id], current.rampGeneration == generation else { return }
                let progress = Float(step) / Float(steps)
                current.node.volume = start + (target - start) * progress
                if step < steps {
                    scheduleStep(step + 1)
                } else {
                    completion?()
                }
            }
        }
        scheduleStep(1)
    }

    private func startEngineIfNeeded() {
        guard !engine.isRunning else { return }
        do {
            try engine.start()
        } catch {
            reportError("無法啟動音訊引擎：%@".localized(error.localizedDescription))
        }
    }

    /// Stopping the engine when nothing plays releases the audio hardware and
    /// lets iOS end the background-audio session.
    private func stopEngineIfIdle() {
        if tracks.isEmpty {
            engine.stop()
        }
    }

    private func reportError(_ message: String) {
        DispatchQueue.main.async { self.onError?(message) }
    }

    // MARK: - Synthesis

    /// Stereo at the session's own rate, so the engine never has to resample
    /// what we generate. It matters most for a tone — resampling a single
    /// partial is exactly where interpolation artefacts are audible.
    private func makeSynthFormat() -> AVAudioFormat? {
        let rate = AVAudioSession.sharedInstance().sampleRate
        return AVAudioFormat(standardFormatWithSampleRate: rate > 0 ? rate : 44_100, channels: 2)
    }

    /// nil for anything that is not generated, which sends the caller to the
    /// buffer path. Sine-based sounds are synthesized rather than looped: a
    /// sine whose period does not divide the buffer length clicks at every
    /// seam, and a binaural pair would need a buffer spanning the least common
    /// multiple of both channels' periods.
    private func makeSourceNode(for sound: SoundDef, format: AVAudioFormat) -> AVAudioSourceNode? {
        if sound.type == .tone, let tone = sound.tone {
            return sourceNode(ToneGenerator(tone: tone, sampleRate: format.sampleRate),
                              format: format)
        }
        if sound.type == .drone, let drone = sound.drone {
            return sourceNode(DroneGenerator(drone: drone, sampleRate: format.sampleRate),
                              format: format)
        }
        return nil
    }

    /// Wraps a generator in a render block.
    ///
    /// Generic rather than taking `any SampleGenerator`: specialization keeps
    /// `nextFrame()` a static call, where an existential would put a witness
    /// lookup — and possibly ARC — in the audio thread's inner loop.
    ///
    /// The block allocates nothing, locks nothing, and touches only the
    /// captured generator.
    private func sourceNode<Generator: SampleGenerator>(
        _ generator: Generator,
        format: AVAudioFormat
    ) -> AVAudioSourceNode {
        var generator = generator
        return AVAudioSourceNode(format: format) { _, _, frameCount, audioBufferList in
            let channels = UnsafeMutableAudioBufferListPointer(audioBufferList)
            guard channels.count >= 2,
                  let left = channels[0].mData?.assumingMemoryBound(to: Float.self),
                  let right = channels[1].mData?.assumingMemoryBound(to: Float.self) else {
                return noErr
            }
            for frame in 0..<Int(frameCount) {
                (left[frame], right[frame]) = generator.nextFrame()
            }
            return noErr
        }
    }

    // MARK: - Buffers

    private func loadBuffer(for sound: SoundDef) -> AVAudioPCMBuffer? {
        switch sound.type {
        case .file:
            if let url = sound.fileURL {
                return loadFileBuffer(url: url)
            }
            guard let fileName = sound.fileName,
                  let url = Bundle.main.url(forResource: fileName, withExtension: "mp3") else {
                return nil
            }
            return loadFileBuffer(url: url)
        case .synth:
            return makeNoiseBuffer(soundId: sound.id, duration: 6.0)
        case .tone, .drone:
            // Routed to a source node by startTrackLocked; never buffered.
            return nil
        }
    }

    private func loadFileBuffer(url: URL) -> AVAudioPCMBuffer? {
        do {
            let file = try AVAudioFile(forReading: url)
            guard let buffer = AVAudioPCMBuffer(
                pcmFormat: file.processingFormat,
                frameCapacity: AVAudioFrameCount(file.length)
            ) else { return nil }
            try file.read(into: buffer)
            return buffer
        } catch {
            return nil
        }
    }

    /// Synth noise colors: white (flat), pink (-3 dB/oct, Paul Kellet filter),
    /// brown (integrated white). Pink/brown are correlated signals, so the
    /// buffer is longer than white needs and the loop seam is crossfaded to
    /// avoid a click every pass.
    private func makeNoiseBuffer(soundId: String, duration: TimeInterval) -> AVAudioPCMBuffer? {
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
            for i in 0..<seam {
                let t = Float(i) / Float(seam)
                samples[i] = next() * (1 - t) + samples[i] * t
            }
        }
        return buffer
    }
}
