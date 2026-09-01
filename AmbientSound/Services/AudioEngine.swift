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

    /// A stack of partials spreads its energy out, so it needs less taming
    /// than a bare sine but more than broadband noise. Shared by the pad and
    /// the descending tone, which are both built that way.
    static let droneDefaultVolume: Float = 0.5

    static func defaultVolume(for type: SoundType) -> Float {
        switch type {
        case .tone: return toneDefaultVolume
        case .drone, .shepard: return droneDefaultVolume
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
        /// nil for voices that must stay put; see `makeOrbit(for:)`.
        var orbit: SpatialOrbit?
    }
    private var tracks: [String: Track] = [:]

    /// Reported on the main queue.
    var onError: ((String) -> Void)?
    /// Fired on the main queue when the active output route disappears
    /// (e.g. headphones unplugged).
    var onRouteDisconnect: (() -> Void)?

    init() {
        configureSession()
        engine.attach(masterMixer)
        engine.connect(masterMixer, to: engine.mainMixerNode, format: nil)
        observeInterruptions()
        observeRouteChanges()
    }

    // MARK: - Session

    /// Declares the category only; activation is deferred to the first voice
    /// (see `startEngineIfNeeded`). `.playback` takes the output away from
    /// whatever the user was already listening to, so merely launching the app
    /// must not seize it — and this runs from `AmbientSoundApp.init`, before a
    /// scene exists, which is the worst moment to ask for the hardware.
    ///
    /// No options: A2DP is implicitly on for output-only categories and cannot
    /// be set explicitly, so `.allowBluetoothA2DP` bought nothing here.
    private func configureSession() {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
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

        // Before anything else: `makeSynthFormat` reads the hardware rate off
        // the session, and an inactive session has none to report.
        startEngineIfNeeded()
        guard engine.isRunning else { return }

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

        node.volume = 0
        if let player = node as? AVAudioPlayerNode, let buffer {
            player.scheduleBuffer(buffer, at: nil, options: .loops)
            player.play()
        }
        tracks[sound.id] = Track(node: node, orbit: Self.makeOrbit(for: sound))
        ramp(sound.id, to: volume, duration: fadeInSec)
        updateSpatialMotionLocked()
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
            updateSpatialMotionLocked()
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

    /// The session must be active before the engine can render, and it is also
    /// what an ended interruption needs re-acquired — restarting the engine
    /// alone would leave it without an output.
    private func startEngineIfNeeded() {
        guard !engine.isRunning else { return }
        do {
            try AVAudioSession.sharedInstance().setActive(true)
            try engine.start()
        } catch {
            reportError("無法啟動音訊引擎：%@".localized(error.localizedDescription))
        }
    }

    /// Stopping the engine when nothing plays releases the audio hardware and
    /// lets iOS end the background-audio session. Deactivating hands the output
    /// back so the music the user had playing before can resume; it can fail
    /// harmlessly if something still holds the session, hence no error report.
    private func stopEngineIfIdle() {
        if tracks.isEmpty {
            engine.stop()
            try? AVAudioSession.sharedInstance()
                .setActive(false, options: [.notifyOthersOnDeactivation])
        }
    }

    private func reportError(_ message: String) {
        DispatchQueue.main.async { self.onError?(message) }
    }

    // MARK: - Spatial motion

    /// How far off-centre a voice swings. A mixer pans a *stereo* input as a
    /// balance — it attenuates the far channel and leaves the near one at
    /// unity — so 1.0 empties one ear completely. 0.8 is unmistakable movement
    /// that still leaves something on both sides.
    private static let spatialFullDepth: Float = 0.8
    /// The volume ramp's step rate, already proven inaudible as steps.
    private static let spatialTickHz = 30.0
    /// Seconds to reach full depth when switched on, and to return to centre
    /// when switched off. Pan is a gain on both channels, so snapping it would
    /// be as audible as a jump in volume.
    private static let spatialEaseSeconds = 2.0

    private var spatialEnabled = false
    private var spatialPeriod = AppSettings.defaultSpatialPeriodSec
    /// Eased toward full depth or back to zero; never the target itself.
    private var spatialDepth: Float = 0
    private var spatialTimer: DispatchSourceTimer?

    /// Tracks feed `masterMixer` rather than the engine's own main mixer, and
    /// that is what makes panning work at all: a mixing property written to a
    /// node wired straight to `mainMixerNode` is dropped until the engine
    /// starts, because the destination bus does not exist before then.
    func setSpatialMotion(enabled: Bool, periodSec: TimeInterval) {
        queue.async { [self] in
            spatialEnabled = enabled
            spatialPeriod = max(1, periodSec)
            updateSpatialMotionLocked()
        }
    }

    /// Binaural tones never move: the effect works by tilting the balance
    /// between the ears, and a binaural beat *is* the difference between what
    /// each ear receives — panning one carrier down would thin the beat and
    /// then take it away. Every generated tone is held still rather than only
    /// the binaural mode, which keeps the rule from depending on a setting the
    /// user can change under a playing track.
    private static func makeOrbit(for sound: SoundDef) -> SpatialOrbit? {
        sound.type == .tone ? nil : SpatialOrbit(id: sound.id)
    }

    /// The timer only runs while something can actually move. With no tracks
    /// there is nothing to pan, and once the effect is off *and* the motion
    /// has eased back to centre there is nothing left to write.
    private func updateSpatialMotionLocked() {
        guard !tracks.isEmpty && (spatialEnabled || spatialDepth > 0) else {
            spatialTimer?.cancel()
            spatialTimer = nil
            // Silence hides the reset, so the next play starts from centre
            // instead of inheriting a stale offset.
            if tracks.isEmpty && !spatialEnabled {
                spatialDepth = 0
            }
            return
        }
        guard spatialTimer == nil else { return }

        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now(), repeating: 1 / Self.spatialTickHz)
        timer.setEventHandler { [weak self] in self?.spatialTick() }
        timer.resume()
        spatialTimer = timer
    }

    private func spatialTick() {
        let step = 1 / Self.spatialTickHz
        let target: Float = spatialEnabled ? Self.spatialFullDepth : 0
        let ease = Float(step / Self.spatialEaseSeconds) * Self.spatialFullDepth
        spatialDepth = spatialDepth < target
            ? min(target, spatialDepth + ease)
            : max(target, spatialDepth - ease)

        for (id, var track) in tracks {
            guard var orbit = track.orbit else { continue }
            track.node.pan = orbit.advance(seconds: step,
                                           period: spatialPeriod,
                                           depth: spatialDepth)
            track.orbit = orbit
            tracks[id] = track
        }

        if !spatialEnabled && spatialDepth == 0 {
            updateSpatialMotionLocked()
        }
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
        if sound.type == .shepard, let shepard = sound.shepard {
            return sourceNode(ShepardGenerator(shepard: shepard, sampleRate: format.sampleRate),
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
            return NoiseBuffer.make(soundId: sound.id, duration: 6.0)
        case .tone, .drone, .shepard:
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
}
