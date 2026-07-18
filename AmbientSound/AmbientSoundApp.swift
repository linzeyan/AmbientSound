import AppIntents
import SwiftUI

@main
struct AmbientSoundApp: App {
    // Single source of truth for the whole app; views receive these via the
    // environment (fixes the old duplicated AudioManager/PlaybackManager).
    @StateObject private var audioStore: AudioStore
    @StateObject private var favoritesStore: FavoritesStore
    @StateObject private var settingsStore: SettingsStore
    @StateObject private var timerStore: TimerStore

    init() {
        UbiquityContainer.warmUp()
        let audio = AudioStore()
        let settings = SettingsStore(audioStore: audio, cloudSync: CloudSync())
        let timer = TimerStore(audioStore: audio, settingsStore: settings)
        _audioStore = StateObject(wrappedValue: audio)
        _favoritesStore = StateObject(wrappedValue: FavoritesStore())
        _settingsStore = StateObject(wrappedValue: settings)
        _timerStore = StateObject(wrappedValue: timer)
        // Shortcuts intents (@Dependency) resolve the same store instances.
        AppDependencyManager.shared.add(dependency: audio)
        AppDependencyManager.shared.add(dependency: timer)
    }

    var body: some Scene {
        WindowGroup {
            MainTabView()
                // Changing the id tears the whole tree down, so literal
                // .localized strings re-resolve when the language changes.
                .id(settingsStore.settings.language)
                .environmentObject(audioStore)
                .environmentObject(favoritesStore)
                .environmentObject(settingsStore)
                .environmentObject(timerStore)
                // Songti everywhere: texts without an explicit font pick up
                // the serif body instead of the system sans.
                .environment(\.font, Theme.serif(17))
                .preferredColorScheme(colorScheme)
        }
    }

    private var colorScheme: ColorScheme? {
        switch settingsStore.settings.appearance {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}
