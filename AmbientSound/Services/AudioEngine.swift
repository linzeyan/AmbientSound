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
    static let fadeInSec: TimeInterval = 1.0
    static let fadeOutSec: TimeInterval = 0.5

    /// Serializes all engine/node mutations; AVAudioEngine is not thread-safe.
    private let queue = DispatchQueue(label: "com.ambientsound.audio-engine")

    private let engine = AVAudioEngine()
    private let masterMixer = AVAudioMixerNode()

    private struct Track {
        let player: AVAudioPlayerNode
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
    /// scheduled).
    private func resumeAfterInterruption() {
        startEngineIfNeeded()
        guard engine.isRunning else { return }
        for track in tracks.values {
            track.player.play()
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

    func stopTrack(_ id: String, fadeSec: TimeInterval = AudioEngine.fadeOutSec) {
        queue.async { [self] in
            stopTrackLocked(id, fadeSec: fadeSec)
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
        guard let buffer = loadBuffer(for: sound) else {
            reportError("無法載入音效：%@".localized(sound.name.localized))
            return
        }

        let player = AVAudioPlayerNode()
        engine.attach(player)
        engine.connect(player, to: masterMixer, format: buffer.format)
        startEngineIfNeeded()
        guard engine.isRunning else {
            engine.detach(player)
            return
        }

        player.scheduleBuffer(buffer, at: nil, options: .loops)
        player.volume = 0
        player.play()
        tracks[sound.id] = Track(player: player)
        ramp(sound.id, to: volume, duration: fadeInSec)
    }

    private func stopTrackLocked(_ id: String, fadeSec: TimeInterval) {
        guard tracks[id] != nil else { return }
        ramp(id, to: 0, duration: fadeSec) { [self] in
            guard let track = tracks.removeValue(forKey: id) else { return }
            track.player.stop()
            engine.detach(track.player)
            stopEngineIfIdle()
        }
    }

    private func setVolumeLocked(_ id: String, _ volume: Float) {
        guard var track = tracks[id] else { return }
        track.rampGeneration += 1 // cancel any in-flight ramp
        tracks[id] = track
        track.player.volume = volume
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
        let start = track.player.volume
        let stepDuration = duration / Double(steps)

        func scheduleStep(_ step: Int) {
            queue.asyncAfter(deadline: .now() + stepDuration) { [self] in
                guard let current = tracks[id], current.rampGeneration == generation else { return }
                let progress = Float(step) / Float(steps)
                current.player.volume = start + (target - start) * progress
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
