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

    var isAnyPlaying: Bool { !tracks.isEmpty }

    private let engine: AudioEngine
    private let recentsRepo: RecentsRepo
    private let customSounds = CustomSoundsRepo()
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

    func toggleSound(_ soundId: String, volume: Float = AudioEngine.defaultVolume) {
        if tracks[soundId] != nil {
            engine.stopTrack(soundId)
            tracks.removeValue(forKey: soundId)
        } else {
            guard let sound = SoundDef.byId(soundId) ?? customSounds.soundDef(id: soundId) else { return }
            engine.playTrack(sound, volume: volume)
            tracks[soundId] = TrackState(volume: volume)
            recentsRepo.push(type: .sound, refId: soundId)
        }
        syncNowPlaying()
    }

    func setVolume(_ soundId: String, _ volume: Float) {
        guard tracks[soundId] != nil else { return }
        engine.setVolume(soundId, volume)
        tracks[soundId]?.volume = volume
    }

    func setMasterVolume(_ volume: Float) {
        engine.setMasterVolume(volume)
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
