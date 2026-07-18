import SwiftUI

/// Editor for a saved mix: rename it, change which sounds are included and
/// each sound's volume. Changes apply only on 儲存.
struct MixEditView: View {
    let mix: SavedMix
    let onSave: (SavedMix) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    /// Included sounds and their volumes; order is restored from allSounds
    /// on save so rows stay stable.
    @State private var volumes: [String: Float]

    private let allSounds: [SoundDef]

    init(mix: SavedMix, onSave: @escaping (SavedMix) -> Void) {
        self.mix = mix
        self.onSave = onSave
        _name = State(initialValue: mix.name)
        _volumes = State(initialValue: Dictionary(
            mix.tracks.map { ($0.soundId, $0.volume) },
            uniquingKeysWith: { first, _ in first }
        ))
        let repo = CustomSoundsRepo()
        allSounds = SoundDef.builtin + repo.listAll().map(repo.soundDef(for:))
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && !volumes.isEmpty
    }

    /// Included sounds float to the top (stable order within each group),
    /// mirroring the mixer's playing-first ordering.
    private var orderedSounds: [SoundDef] {
        allSounds.filter { volumes[$0.id] != nil } + allSounds.filter { volumes[$0.id] == nil }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("編輯組合".localized)
                    .font(Theme.serif(20).bold())
                    .foregroundColor(Theme.text)
                Spacer()
                Button {
                    save()
                } label: {
                    Text("儲存".localized)
                        .fontWeight(.medium)
                        .foregroundColor(canSave ? .white : Theme.textDim)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(canSave ? Theme.accent : Theme.bgElevated)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(!canSave)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("組合名稱".localized)
                    .font(Theme.serif(12))
                    .foregroundColor(Theme.textDim)
                TextField("", text: $name)
                    .padding(12)
                    .background(Theme.bgElevated)
                    .cornerRadius(8)
                    .foregroundColor(Theme.text)
            }

            ScrollView {
                VStack(spacing: 10) {
                    ForEach(orderedSounds) { sound in
                        soundRow(sound)
                    }
                }
                .animation(.easeOut(duration: 0.3), value: volumes.keys.sorted())
            }
        }
        .padding(20)
        .background(Theme.bg.ignoresSafeArea())
    }

    private func soundRow(_ sound: SoundDef) -> some View {
        let volume = volumes[sound.id]
        return VStack(spacing: 8) {
            Button {
                if volume == nil {
                    volumes[sound.id] = AudioEngine.defaultVolume
                } else {
                    volumes.removeValue(forKey: sound.id)
                }
            } label: {
                HStack {
                    Image(systemName: volume != nil ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 17))
                        .foregroundColor(volume != nil ? Theme.accent : Theme.textDim)
                    Text(sound.name.localized)
                        .foregroundColor(Theme.text)
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(sound.name.localized)
            .accessibilityAddTraits(volume != nil ? .isSelected : [])

            if let volume {
                VolumeSliderView(value: volume) { volumes[sound.id] = $0 }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Theme.bgElevated)
        .cornerRadius(Theme.cornerRadius)
    }

    private func save() {
        var updated = mix
        updated.name = name.trimmingCharacters(in: .whitespaces)
        updated.tracks = allSounds.compactMap { sound in
            volumes[sound.id].map { SavedMix.Track(soundId: sound.id, volume: $0) }
        }
        onSave(updated)
        dismiss()
    }
}
