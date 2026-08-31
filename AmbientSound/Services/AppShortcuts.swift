import AppIntents
import Foundation

/// Shortcuts / Siri surface: play a sound, stop everything, set the sleep
/// timer. Intents run inside the app process (background launch when the app
/// isn't running), so they drive the same stores as the UI.
///
/// The iOS Clock timer's「停止播放」works through the lock-screen channel
/// instead: it sends a remote pause/stop command to the Now Playing app,
/// which NowPlayingManager already routes to stopAll.

/// A pickable sound (builtin + user-imported).
struct SoundEntity: AppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "聲音")
    static let defaultQuery = SoundQuery()

    let id: String
    let name: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)")
    }
}

struct SoundQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [SoundEntity] {
        allEntities().filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [SoundEntity] {
        allEntities()
    }

    private func allEntities() -> [SoundEntity] {
        // Builtin names are localization keys; user-authored ones pass through
        // unchanged (`.localized` falls back to the string itself).
        SoundCatalog.all.map { SoundEntity(id: $0.id, name: $0.name.localized) }
    }
}

/// AudioStartingIntent tells the system this background run starts audio,
/// so the process is kept alive for playback.
struct PlaySoundIntent: AudioStartingIntent {
    static let title: LocalizedStringResource = "播放聲音"

    @Parameter(title: "聲音")
    var sound: SoundEntity

    @Dependency
    private var audioStore: AudioStore

    @MainActor
    func perform() async throws -> some IntentResult {
        audioStore.play(sound.id)
        return .result()
    }
}

struct StopPlaybackIntent: AppIntent {
    static let title: LocalizedStringResource = "停止播放"

    @Dependency
    private var audioStore: AudioStore
    @Dependency
    private var timerStore: TimerStore

    @MainActor
    func perform() async throws -> some IntentResult {
        timerStore.cancel()
        audioStore.stopAll(fadeSec: 1)
        return .result()
    }
}

struct SetSleepTimerIntent: AppIntent {
    static let title: LocalizedStringResource = "設定睡眠定時"

    @Parameter(title: "分鐘", inclusiveRange: (1, 480))
    var minutes: Int

    @Dependency
    private var timerStore: TimerStore

    @MainActor
    func perform() async throws -> some IntentResult {
        timerStore.start(totalMin: minutes)
        return .result()
    }
}

struct AmbientSoundShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: PlaySoundIntent(),
            phrases: [
                "在\(.applicationName)播放\(\.$sound)",
                "Play \(\.$sound) in \(.applicationName)",
            ],
            shortTitle: "播放聲音",
            systemImageName: "play.fill"
        )
        AppShortcut(
            intent: StopPlaybackIntent(),
            phrases: [
                "停止\(.applicationName)",
                "Stop \(.applicationName)",
            ],
            shortTitle: "停止播放",
            systemImageName: "stop.fill"
        )
        AppShortcut(
            intent: SetSleepTimerIntent(),
            phrases: [
                "\(.applicationName)睡眠定時",
                "Set a sleep timer in \(.applicationName)",
            ],
            shortTitle: "睡眠定時",
            systemImageName: "timer"
        )
    }
}
