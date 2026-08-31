import SwiftUI

/// Mixer route (moonseal Mixer.svelte): every sound is a row; active rows get
/// an accent outline and expose their own volume slider.
struct MixerView: View {
    @EnvironmentObject private var audioStore: AudioStore
    @EnvironmentObject private var favoritesStore: FavoritesStore

    private let mixesRepo = MixesRepo()
    /// Cached rather than read from SoundCatalog in the body: this list is
    /// touched on every render pass while a slider moves.
    @State private var allSounds: [SoundDef] = []
    @State private var namingMix = false
    @State private var mixName = ""

    var body: some View {
        PageScaffold(title: "混音", hint: "同時播放多個音效，各自調整音量。") {
            VStack(spacing: 12) {
                if audioStore.isAnyPlaying {
                    saveMixButton
                }
                ForEach(orderedSounds) { sound in
                    MixerRowView(sound: sound)
                }
            }
            .animation(.easeOut(duration: 0.3), value: Array(audioStore.tracks.keys).sorted())
        }
        .onAppear { allSounds = SoundCatalog.all }
        .onReceive(NotificationCenter.default.publisher(for: CloudSync.didApplyRemoteChanges)) { _ in
            allSounds = SoundCatalog.all
        }
        .alert("收藏目前組合".localized, isPresented: $namingMix) {
            TextField("組合名稱".localized, text: $mixName)
            Button("儲存".localized) { saveCurrentMix() }
            Button("取消".localized, role: .cancel) {}
        }
    }

    private var saveMixButton: some View {
        Button {
            // Suggest a name from the playing sounds; user can overwrite.
            mixName = playingSounds.prefix(3).map { $0.name.localized }.joined(separator: "・")
            namingMix = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "heart")
                    .font(.system(size: 14))
                Text("收藏目前組合".localized)
                    .font(Theme.serif(15))
            }
            .foregroundColor(Theme.accent)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(Theme.bgElevated)
            .cornerRadius(Theme.cornerRadius)
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cornerRadius)
                    .stroke(Theme.accent.opacity(0.5), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var playingSounds: [SoundDef] {
        orderedSounds.filter { audioStore.isPlaying($0.id) }
    }

    private func saveCurrentMix() {
        let tracks = playingSounds.compactMap { sound in
            audioStore.tracks[sound.id].map { SavedMix.Track(soundId: sound.id, volume: $0.volume) }
        }
        guard !tracks.isEmpty else { return }
        let trimmed = mixName.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallback = playingSounds.prefix(3).map { $0.name.localized }.joined(separator: "・")
        let mix = mixesRepo.add(name: trimmed.isEmpty ? fallback : trimmed, tracks: tracks)
        favoritesStore.toggle(type: .mix, refId: mix.id)
    }

    /// Playing rows float to the top (stable order within each group), so the
    /// active mix is always visible without scrolling.
    private var orderedSounds: [SoundDef] {
        allSounds.filter { audioStore.isPlaying($0.id) }
            + allSounds.filter { !audioStore.isPlaying($0.id) }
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
