import Foundation
import MediaPlayer

/// Lock-screen / Control Center integration. moonseal's spec lists Media
/// Session as a web non-goal, but on iOS a sleep app without lock-screen
/// controls is broken UX, so we add it.
@MainActor
final class NowPlayingManager {
    var onPlay: (() -> Void)?
    var onPause: (() -> Void)?

    private let center = MPNowPlayingInfoCenter.default()

    init() {
        let commands = MPRemoteCommandCenter.shared()
        commands.playCommand.addTarget { [weak self] _ in
            guard let self, let onPlay else { return .commandFailed }
            onPlay()
            return .success
        }
        commands.pauseCommand.addTarget { [weak self] _ in
            guard let self, let onPause else { return .commandFailed }
            onPause()
            return .success
        }
        commands.stopCommand.addTarget { [weak self] _ in
            guard let self, let onPause else { return .commandFailed }
            onPause()
            return .success
        }
        commands.togglePlayPauseCommand.addTarget { [weak self] _ in
            guard let self else { return .commandFailed }
            // The lock screen can't know our state; route on rate.
            if center.nowPlayingInfo?[MPNowPlayingInfoPropertyPlaybackRate] as? Double == 1.0 {
                onPause?()
            } else {
                onPlay?()
            }
            return .success
        }
        commands.nextTrackCommand.isEnabled = false
        commands.previousTrackCommand.isEnabled = false
    }

    func update(title: String?, isPlaying: Bool) {
        guard let title else {
            center.nowPlayingInfo = nil
            return
        }
        center.nowPlayingInfo = [
            MPMediaItemPropertyTitle: title,
            MPMediaItemPropertyArtist: "AmbientSound",
            MPNowPlayingInfoPropertyIsLiveStream: true,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
        ]
    }
}
