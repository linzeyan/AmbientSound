import SwiftUI

/// Global player bar (moonseal PlayerBar.svelte): docked above the tab bar
/// whenever anything plays; expands to master volume + sleep timer dial.
struct PlayerBarView: View {
    @EnvironmentObject private var audioStore: AudioStore
    @EnvironmentObject private var settingsStore: SettingsStore
    @EnvironmentObject private var timerStore: TimerStore

    @State private var expanded = false

    var body: some View {
        if audioStore.isAnyPlaying {
            VStack(spacing: 12) {
                HStack {
                    Text("%d 個音效播放中".localized(audioStore.tracks.count))
                        .fontWeight(.semibold)
                        .foregroundColor(Theme.text)

                    Spacer()

                    Button {
                        timerStore.cancel()
                        audioStore.stopAll(fadeSec: 1)
                    } label: {
                        Text("停止".localized)
                            .font(Theme.serif(13))
                            .foregroundColor(Theme.danger)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(Theme.bg)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(.easeOut(duration: 0.2)) { expanded.toggle() }
                }

                if expanded {
                    VolumeSliderView(
                        value: settingsStore.settings.masterVolume,
                        label: "主音量".localized
                    ) { volume in
                        settingsStore.setMasterVolume(volume)
                    }
                    TimerDialView()
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Theme.bgElevated)
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(Theme.hairline)
                    .frame(height: 1)
            }
        }
    }
}

/// Sleep timer presets / countdown (moonseal TimerDial.svelte).
struct TimerDialView: View {
    @EnvironmentObject private var timerStore: TimerStore
    @EnvironmentObject private var settingsStore: SettingsStore

    private static let presets = [15, 30, 45, 60, 90]

    var body: some View {
        if timerStore.running {
            HStack(spacing: 16) {
                Text(formatted(timerStore.remainingSec))
                    .font(.system(size: 17))
                    .monospacedDigit()
                    .foregroundColor(Theme.text)
                Button("取消".localized) {
                    timerStore.cancel()
                }
                .font(Theme.serif(13))
                .foregroundColor(Theme.danger)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Theme.bg)
                .clipShape(Capsule())
                .buttonStyle(.plain)
                Spacer()
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text("睡眠定時".localized)
                    .font(Theme.serif(12))
                    .foregroundColor(Theme.textDim)
                HStack(spacing: 6) {
                    ForEach(presetList, id: \.self) { minutes in
                        Button {
                            timerStore.start(totalMin: minutes)
                        } label: {
                            Text("%d 分".localized(minutes))
                        }
                        .font(Theme.serif(13))
                        .foregroundColor(Theme.text)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Theme.bg)
                        .clipShape(Capsule())
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// The user's preferred duration (settings) leads the preset row.
    private var presetList: [Int] {
        guard let preferred = settingsStore.settings.defaultTimerMin else { return Self.presets }
        return [preferred] + Self.presets.filter { $0 != preferred }
    }

    private func formatted(_ seconds: Int) -> String {
        String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}
