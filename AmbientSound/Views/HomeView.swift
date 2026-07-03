import SwiftUI
import UniformTypeIdentifiers

struct HomeView: View {
    @EnvironmentObject private var audioStore: AudioStore
    @EnvironmentObject private var favoritesStore: FavoritesStore

    private let columns = [GridItem(.adaptive(minimum: 140), spacing: 16)]
    private let repo = CustomSoundsRepo()

    @State private var customs: [CustomSound] = []
    @State private var importing = false
    @State private var editing: CustomSound?
    @State private var pendingDelete: CustomSound?

    var body: some View {
        PageScaffold(title: "聲音") {
            LazyVGrid(columns: columns, spacing: 16) {
                ForEach(SoundDef.builtin) { sound in
                    SoundCardView(sound: sound)
                }
                ForEach(customs) { custom in
                    SoundCardView(sound: repo.soundDef(for: custom))
                        .contextMenu {
                            Button("編輯".localized) { editing = custom }
                            Button("刪除".localized, role: .destructive) { pendingDelete = custom }
                        }
                }
                AddSoundCardView { importing = true }
            }
        }
        .onAppear(perform: refresh)
        .onReceive(NotificationCenter.default.publisher(for: CloudSync.didApplyRemoteChanges)) { _ in
            refresh()
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.audio]) { result in
            guard case .success(let url) = result else { return }
            do {
                // Open the editor right away so the user names the new card.
                editing = try repo.importSound(from: url)
                refresh()
            } catch {
                audioStore.error = "無法匯入音檔：%@".localized(error.localizedDescription)
            }
        }
        .sheet(item: $editing) { sound in
            CustomSoundEditView(sound: sound) { updated in
                repo.update(updated)
                refresh()
            }
        }
        .confirmationDialog(
            "確定刪除這個聲音？".localized,
            isPresented: Binding(
                get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("刪除".localized, role: .destructive) {
                if let sound = pendingDelete {
                    delete(sound)
                }
                pendingDelete = nil
            }
        }
    }

    private func refresh() {
        customs = repo.listAll()
        repo.kickDownloads()
    }

    private func delete(_ sound: CustomSound) {
        if audioStore.isPlaying(sound.id) {
            audioStore.toggleSound(sound.id)
        }
        if favoritesStore.isFavorite(type: .sound, refId: sound.id) {
            favoritesStore.toggle(type: .sound, refId: sound.id)
        }
        repo.delete(id: sound.id)
        refresh()
    }
}

/// Dashed "+" card at the end of the grid; opens the audio file picker.
private struct AddSoundCardView: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    VStack(spacing: 10) {
                        Image(systemName: "plus")
                            .font(.system(size: 30))
                        Text("新增聲音".localized)
                            .font(Theme.serif(14))
                    }
                    .foregroundColor(Theme.textDim)
                }
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.cornerRadius)
                        .strokeBorder(
                            Theme.textDim.opacity(0.5),
                            style: StrokeStyle(lineWidth: 1, dash: [6, 4])
                        )
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("新增聲音".localized)
    }
}

/// Card settings for a user-imported sound: display name + the single
/// character shown on the card.
private struct CustomSoundEditView: View {
    let sound: CustomSound
    let onSave: (CustomSound) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var glyph: String

    init(sound: CustomSound, onSave: @escaping (CustomSound) -> Void) {
        self.sound = sound
        self.onSave = onSave
        _name = State(initialValue: sound.name)
        _glyph = State(initialValue: sound.glyph)
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty
            && !glyph.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Text("編輯聲音".localized)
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
                Text("名稱".localized)
                    .font(Theme.serif(12))
                    .foregroundColor(Theme.textDim)
                TextField("", text: $name)
                    .padding(12)
                    .background(Theme.bgElevated)
                    .cornerRadius(8)
                    .foregroundColor(Theme.text)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("代表字".localized)
                    .font(Theme.serif(12))
                    .foregroundColor(Theme.textDim)
                TextField("", text: $glyph)
                    .padding(12)
                    .background(Theme.bgElevated)
                    .cornerRadius(8)
                    .foregroundColor(Theme.text)
                    .onChange(of: glyph) { value in
                        // The card shows exactly one character.
                        glyph = String(value.prefix(1))
                    }
            }

            Spacer()
        }
        .padding(20)
        .background(Theme.bg.ignoresSafeArea())
        .presentationDetents([.medium])
    }

    private func save() {
        var updated = sound
        updated.name = name.trimmingCharacters(in: .whitespaces)
        updated.glyph = String(glyph.trimmingCharacters(in: .whitespaces).prefix(1))
        onSave(updated)
        dismiss()
    }
}
