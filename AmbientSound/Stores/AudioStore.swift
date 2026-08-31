import Foundation
import Combine

/// State layer between views and AudioEngine (moonseal's integrated
/// audioStore). Views only read published state and call methods here.
///
/// Every engine call is queued on AudioEngine's serial queue, so rapid taps
/// stay ordered without extra guarding.
@MainActor
final class AudioStore: ObservableObject {
    struct TrackState: Equatable {
        var volume: Float
    }

    /// Currently playing sounds keyed by SoundDef.id.
    @Published private(set) var tracks: [String: TrackState] = [:]
    @Published var error: String?
    /// Drives the tone editor's audition button. The preview deliberately
    /// lives outside `tracks`.
    @Published private(set) var isPreviewingTone = false

    var isAnyPlaying: Bool { !tracks.isEmpty }

    /// Reserved id for the tone editor's preview track. Prefixed so it can
    /// never collide with a UUID from either custom-sound repo.
    private static let previewId = "__tone-preview"

    private let engine: AudioEngine
    private let recentsRepo: RecentsRepo
    private let nowPlaying = NowPlayingManager()

    /// Volumes playing before the last stop, so the lock screen's play
    /// button can bring the mix back.
    private var lastSnapshot: [String: Float]?

    init(engine: AudioEngine = AudioEngine(), recentsRepo: RecentsRepo = RecentsRepo()) {
        self.engine = engine
        self.recentsRepo = recentsRepo
        engine.onError = { [weak self] message in
            self?.error = message
        }
        engine.onRouteDisconnect = { [weak self] in
            // Headphones unplugged: iOS convention is to pause, not blast
            // the speaker.
            self?.stopAll(fadeSec: 0.5)
        }
        nowPlaying.onPause = { [weak self] in
            self?.stopAll(fadeSec: 0.5)
        }
        nowPlaying.onPlay = { [weak self] in
            self?.resumeFromSnapshot()
        }
    }

    func isPlaying(_ soundId: String) -> Bool {
        tracks[soundId] != nil
    }

    /// Start-only entry point (Shortcuts): no-op when already playing, so a
    /// repeated "play rain" never accidentally stops it.
    func play(_ soundId: String) {
        guard tracks[soundId] == nil else { return }
        toggleSound(soundId)
    }

    /// Replaces whatever is playing with a saved mix. Tracks whose sound no
    /// longer exists (a deleted custom sound) are skipped by toggleSound.
    func playMix(_ mixTracks: [SavedMix.Track]) {
        stopAll(fadeSec: 0.5)
        for track in mixTracks {
            toggleSound(track.soundId, volume: min(max(track.volume, 0), 1))
        }
    }

    /// `volume` nil means "whatever this kind of sound should start at" —
    /// tones need a lower opening level than recordings or noise.
    func toggleSound(_ soundId: String, volume: Float? = nil) {
        if tracks[soundId] != nil {
            engine.stopTrack(soundId)
            tracks.removeValue(forKey: soundId)
        } else {
            guard let sound = SoundCatalog.byId(soundId) else { return }
            let level = volume ?? AudioEngine.defaultVolume(for: sound.type)
            engine.playTrack(sound, volume: level)
            tracks[soundId] = TrackState(volume: level)
            recentsRepo.push(type: .sound, refId: soundId)
        }
        syncNowPlaying()
    }

    /// Rebuilds a playing track whose definition changed under it (an edited
    /// tone: its render block captured the old frequencies). The restart has
    /// to wait for the stop ramp to finish — until the engine detaches the old
    /// node it still holds the id, and a play would only re-set its volume.
    func restartIfPlaying(_ soundId: String) {
        guard let state = tracks[soundId] else { return }
        let volume = state.volume
        tracks.removeValue(forKey: soundId)
        engine.stopTrack(soundId, fadeSec: 0.25) { [weak self] in
            self?.toggleSound(soundId, volume: volume)
        }
    }

    /// Auditions an unsaved tone from the editor. It plays under a reserved
    /// id, so it never shows up in the mixer, in recents, or in a saved mix.
    func previewTone(_ tone: CustomTone) {
        let def = SoundDef(id: Self.previewId, name: tone.name, type: .tone,
                           fileName: nil, glyph: tone.glyph, tone: tone)
        engine.playTrack(def, volume: AudioEngine.toneDefaultVolume, fadeInSec: 0.2)
        isPreviewingTone = true
    }

    /// Same reserved slot as previewTone — only one editor sheet can be open,
    /// so the two can never need it at once.
    func previewDrone(_ drone: CustomDrone) {
        let def = SoundDef(id: Self.previewId, name: drone.name, type: .drone,
                           fileName: nil, glyph: drone.glyph, drone: drone)
        engine.playTrack(def, volume: AudioEngine.droneDefaultVolume, fadeInSec: 0.2)
        isPreviewingTone = true
    }

    func previewShepard(_ shepard: CustomShepard) {
        let def = SoundDef(id: Self.previewId, name: shepard.name, type: .shepard,
                           fileName: nil, glyph: shepard.glyph, shepard: shepard)
        engine.playTrack(def, volume: AudioEngine.droneDefaultVolume, fadeInSec: 0.2)
        isPreviewingTone = true
    }

    func stopTonePreview() {
        guard isPreviewingTone else { return }
        engine.stopTrack(Self.previewId, fadeSec: 0.2)
        isPreviewingTone = false
    }

    func setVolume(_ soundId: String, _ volume: Float) {
        guard tracks[soundId] != nil else { return }
        engine.setVolume(soundId, volume)
        tracks[soundId]?.volume = volume
    }

    func setMasterVolume(_ volume: Float) {
        engine.setMasterVolume(volume)
    }

    func setSpatialMotion(enabled: Bool, periodSec: TimeInterval) {
        engine.setSpatialMotion(enabled: enabled, periodSec: periodSec)
    }

    /// Sleep-timer fade: audio ramps to silence but state stays intact until
    /// the timer's final stopAll.
    func masterFadeOut(_ seconds: TimeInterval) {
        engine.masterFadeOut(seconds)
    }

    func stopAll(fadeSec: TimeInterval = AudioEngine.fadeOutSec) {
        if !tracks.isEmpty {
            lastSnapshot = tracks.mapValues(\.volume)
        }
        engine.stopAll(fadeSec: fadeSec)
        tracks.removeAll()
        // stopAll reaches every engine track, the editor preview included, so
        // the audition button must not stay lit.
        isPreviewingTone = false
        syncNowPlaying()
    }

    // MARK: - Private

    private func resumeFromSnapshot() {
        guard tracks.isEmpty, let volumes = lastSnapshot else { return }
        for (id, volume) in volumes {
            toggleSound(id, volume: volume)
        }
    }

    private func syncNowPlaying() {
        if !tracks.isEmpty {
            nowPlaying.update(title: "%d 個音效播放中".localized(tracks.count), isPlaying: true)
        } else if let volumes = lastSnapshot {
            // Keep a paused entry while a snapshot exists so the lock
            // screen's play button can resume; clear only on cold state.
            nowPlaying.update(title: "%d 個音效播放中".localized(volumes.count), isPlaying: false)
        } else {
            nowPlaying.update(title: nil, isPlaying: false)
        }
    }
}
