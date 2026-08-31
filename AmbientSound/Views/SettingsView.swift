import SwiftUI

/// Settings tab, grouped by concern: playback, appearance & language, sync.
struct SettingsView: View {
    @EnvironmentObject private var settingsStore: SettingsStore

    @State private var customTimerOn = false

    private static let timerPresets = [15, 30, 45, 60]

    var body: some View {
        PageScaffold(title: "設定") {
            VStack(alignment: .leading, spacing: 24) {
                section("播放") {
                    VolumeSliderView(
                        value: settingsStore.settings.masterVolume,
                        label: "主音量 %d%%".localized(Int(settingsStore.settings.masterVolume * 100))
                    ) { volume in
                        settingsStore.setMasterVolume(volume)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("計時結束淡出 %d 秒".localized(Int(settingsStore.settings.fadeOutOnTimerSec)))
                            .font(Theme.serif(12))
                            .foregroundColor(Theme.textDim)
                        Slider(
                            value: Binding(
                                get: { settingsStore.settings.fadeOutOnTimerSec },
                                set: { settingsStore.setFadeOutOnTimerSec($0) }
                            ),
                            in: 5...60,
                            step: 5
                        )
                        .tint(Theme.accent)
                    }

                    defaultTimerRow
                    spatialMotionRow
                }

                section("外觀與語言") {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("外觀".localized)
                            .font(Theme.serif(12))
                            .foregroundColor(Theme.textDim)
                        Picker("外觀".localized, selection: Binding(
                            get: { settingsStore.settings.appearance },
                            set: { settingsStore.setAppearance($0) }
                        )) {
                            Text("跟隨系統".localized).tag(Appearance.system)
                            Text("淺色".localized).tag(Appearance.light)
                            Text("深色".localized).tag(Appearance.dark)
                        }
                        .pickerStyle(.segmented)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("語言".localized)
                            .font(Theme.serif(12))
                            .foregroundColor(Theme.textDim)
                        Picker("語言".localized, selection: Binding(
                            get: { settingsStore.settings.language },
                            set: { settingsStore.setLanguage($0) }
                        )) {
                            Text("跟隨系統".localized).tag(AppLanguage.system)
                            // Language names stay in their own language
                            // (standard picker convention), so verbatim.
                            Text(verbatim: "正體中文").tag(AppLanguage.zhHant)
                            Text(verbatim: "English").tag(AppLanguage.en)
                        }
                        .pickerStyle(.segmented)
                    }
                }

                section("同步") {
                    VStack(alignment: .leading, spacing: 6) {
                        Toggle(isOn: Binding(
                            get: { settingsStore.settings.iCloudSyncEnabled },
                            set: { settingsStore.setICloudSync($0) }
                        )) {
                            Text("iCloud 同步".localized)
                                .font(Theme.serif(12))
                                .foregroundColor(Theme.textDim)
                        }
                        .tint(Theme.accent)
                        Text("同步收藏、最近播放、自訂聲音與混音組合".localized)
                            .font(Theme.serif(11))
                            .foregroundColor(Theme.textDim.opacity(0.8))
                    }
                }
            }
        }
        .onAppear {
            if let minutes = settingsStore.settings.defaultTimerMin,
               !Self.timerPresets.contains(minutes) {
                customTimerOn = true
            }
        }
    }

    /// Slow left-right orbit ("8D"). The period only appears while the effect
    /// is on, since it means nothing otherwise.
    private var spatialMotionRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(isOn: Binding(
                get: { settingsStore.settings.spatialMotionEnabled },
                set: { settingsStore.setSpatialMotionEnabled($0) }
            )) {
                Text("空間環繞".localized)
                    .font(Theme.serif(12))
                    .foregroundColor(Theme.textDim)
            }
            .tint(Theme.accent)
            Text("聲音緩慢繞行左右，戴耳機最明顯".localized)
                .font(Theme.serif(11))
                .foregroundColor(Theme.textDim.opacity(0.8))

            if settingsStore.settings.spatialMotionEnabled {
                Text("繞行一圈 %d 秒".localized(Int(settingsStore.settings.spatialPeriodSec)))
                    .font(Theme.serif(12))
                    .foregroundColor(Theme.textDim)
                Slider(
                    value: Binding(
                        get: { settingsStore.settings.spatialPeriodSec },
                        set: { settingsStore.setSpatialPeriodSec($0) }
                    ),
                    in: AppSettings.spatialPeriodRange,
                    step: 2
                )
                .tint(Theme.accent)
            }
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.localized)
                .font(Theme.serif(18).bold())
                .foregroundColor(Theme.text)
            VStack(alignment: .leading, spacing: 16, content: content)
                .padding(16)
                .background(Theme.bgElevated)
                .cornerRadius(Theme.cornerRadius)
        }
    }

    /// Default timer length: 無 / fixed presets / 自訂 (free slider). The
    /// segmented control keeps showing 自訂 while the slider is visible even
    /// if it lands on a preset value, so the slider doesn't vanish mid-drag.
    private var defaultTimerRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("預設計時時長".localized)
                .font(Theme.serif(12))
                .foregroundColor(Theme.textDim)
            Picker("預設計時時長".localized, selection: Binding(
                get: {
                    if customTimerOn { return -1 }
                    guard let minutes = settingsStore.settings.defaultTimerMin else { return 0 }
                    return Self.timerPresets.contains(minutes) ? minutes : -1
                },
                set: { selection in
                    switch selection {
                    case 0:
                        customTimerOn = false
                        settingsStore.setDefaultTimerMin(nil)
                    case -1:
                        customTimerOn = true
                        settingsStore.setDefaultTimerMin(settingsStore.settings.defaultTimerMin ?? 90)
                    default:
                        customTimerOn = false
                        settingsStore.setDefaultTimerMin(selection)
                    }
                }
            )) {
                Text("無".localized).tag(0)
                ForEach(Self.timerPresets, id: \.self) { minutes in
                    Text("%d 分".localized(minutes)).tag(minutes)
                }
                Text("自訂".localized).tag(-1)
            }
            .pickerStyle(.segmented)

            if customTimerOn {
                let minutes = settingsStore.settings.defaultTimerMin ?? 90
                Text("%d 分".localized(minutes))
                    .font(Theme.serif(12))
                    .foregroundColor(Theme.textDim)
                Slider(
                    value: Binding(
                        get: { Double(minutes) },
                        set: { settingsStore.setDefaultTimerMin(Int($0)) }
                    ),
                    in: 5...180,
                    step: 5
                )
                .tint(Theme.accent)
            }
        }
    }
}
