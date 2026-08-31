import Foundation
import Combine

/// Persisted user preferences (moonseal's 我的 page settings). Master volume
/// is applied to the engine immediately, on launch and on every change.
@MainActor
final class SettingsStore: ObservableObject {
    @Published private(set) var settings: AppSettings

    private let repo: SettingsRepo
    private let audioStore: AudioStore
    private let cloudSync: CloudSync?

    init(repo: SettingsRepo = SettingsRepo(), audioStore: AudioStore, cloudSync: CloudSync? = nil) {
        self.repo = repo
        self.audioStore = audioStore
        self.cloudSync = cloudSync
        settings = repo.load()
        audioStore.setMasterVolume(settings.masterVolume)
        audioStore.setSpatialMotion(enabled: settings.spatialMotionEnabled,
                                    periodSec: settings.spatialPeriodSec)
        L10n.setLanguage(settings.language.localeCode)
        if settings.iCloudSyncEnabled {
            cloudSync?.setEnabled(true)
        }
    }

    func setMasterVolume(_ volume: Float) {
        settings.masterVolume = volume
        audioStore.setMasterVolume(volume)
        repo.save(settings)
    }

    func setFadeOutOnTimerSec(_ seconds: TimeInterval) {
        settings.fadeOutOnTimerSec = seconds
        repo.save(settings)
    }

    func setDefaultTimerMin(_ minutes: Int?) {
        settings.defaultTimerMin = minutes
        repo.save(settings)
    }

    func setSpatialMotionEnabled(_ on: Bool) {
        settings.spatialMotionEnabled = on
        applySpatialMotion()
    }

    func setSpatialPeriodSec(_ seconds: TimeInterval) {
        settings.spatialPeriodSec = seconds
        applySpatialMotion()
    }

    private func applySpatialMotion() {
        audioStore.setSpatialMotion(enabled: settings.spatialMotionEnabled,
                                    periodSec: settings.spatialPeriodSec)
        repo.save(settings)
    }

    func setAppearance(_ appearance: Appearance) {
        settings.appearance = appearance
        repo.save(settings)
    }

    func setLanguage(_ language: AppLanguage) {
        settings.language = language
        L10n.setLanguage(language.localeCode)
        repo.save(settings)
    }

    func setICloudSync(_ on: Bool) {
        settings.iCloudSyncEnabled = on
        repo.save(settings)
        // Save first: CustomSoundsRepo derives its active container from the
        // persisted setting, and the file move must match the new state.
        CustomSoundsRepo().migrateFiles(toCloud: on)
        cloudSync?.setEnabled(on)
    }
}
