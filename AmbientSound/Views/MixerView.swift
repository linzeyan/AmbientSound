import SwiftUI

/// Mixer route (moonseal Mixer.svelte): every sound is a row; active rows get
/// an accent outline and expose their own volume slider.
struct MixerView: View {
    @EnvironmentObject private var audioStore: AudioStore

    private let repo = CustomSoundsRepo()
    @State private var customs: [CustomSound] = []

    var body: some View {
        PageScaffold(title: "混音", hint: "同時播放多個音效，各自調整音量。") {
            VStack(spacing: 12) {
                ForEach(SoundDef.builtin) { sound in
                    MixerRowView(sound: sound)
                }
                ForEach(customs) { custom in
                    MixerRowView(sound: repo.soundDef(for: custom))
                }
            }
        }
        .onAppear { customs = repo.listAll() }
        .onReceive(NotificationCenter.default.publisher(for: CloudSync.didApplyRemoteChanges)) { _ in
            customs = repo.listAll()
        }
    }
}

private struct MixerRowView: View {
    let sound: SoundDef
    @EnvironmentObject private var audioStore: AudioStore

    private var track: AudioStore.TrackState? { audioStore.tracks[sound.id] }

    var body: some View {
        VStack(spacing: 8) {
            Button {
                audioStore.toggleSound(sound.id)
            } label: {
                HStack {
                    Text(sound.name.localized)
                        .foregroundColor(Theme.text)
                    Spacer()
                    Text((track != nil ? "播放中" : "已停止").localized)
                        .font(Theme.serif(13))
                        .foregroundColor(Theme.textDim)
                }
            }
            .buttonStyle(.plain)

            if let track {
                VolumeSliderView(value: track.volume) { volume in
                    audioStore.setVolume(sound.id, volume)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(Theme.bgElevated)
        .cornerRadius(Theme.cornerRadius)
        .overlay(
            RoundedRectangle(cornerRadius: Theme.cornerRadius)
                .stroke(track != nil ? Theme.accent : .clear, lineWidth: 1)
        )
        .animation(.easeOut(duration: 0.15), value: track != nil)
    }
}
