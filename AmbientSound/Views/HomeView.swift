import SwiftUI
import UniformTypeIdentifiers

struct HomeView: View {
    @EnvironmentObject private var audioStore: AudioStore
    @EnvironmentObject private var favoritesStore: FavoritesStore

    private let columns = [GridItem(.adaptive(minimum: 140), spacing: 16)]
    private let repo = CustomSoundsRepo()
    private let tonesRepo = CustomTonesRepo()
    private let dronesRepo = CustomDronesRepo()
    private let shepardsRepo = CustomShepardsRepo()

    @State private var customs: [CustomSound] = []
    @State private var tones: [CustomTone] = []
    @State private var drones: [CustomDrone] = []
    @State private var shepards: [CustomShepard] = []
    @State private var importing = false
    @State private var sheet: ActiveSheet?
    @State private var pendingDelete: DeleteTarget?

    /// One sheet state instead of several `.sheet(item:)` modifiers, which are
    /// unreliable when stacked on a single view.
    private enum ActiveSheet: Identifiable {
        case editSound(CustomSound)
        case editTone(CustomTone)
        case newTone
        case editDrone(CustomDrone)
        case newDrone
        case editShepard(CustomShepard)
        case newShepard

        var id: String {
            switch self {
            case .editSound(let sound): return "sound-\(sound.id)"
            case .editTone(let tone): return "tone-\(tone.id)"
            case .newTone: return "new-tone"
            case .editDrone(let drone): return "drone-\(drone.id)"
            case .newDrone: return "new-drone"
            case .editShepard(let shepard): return "shepard-\(shepard.id)"
            case .newShepard: return "new-shepard"
            }
        }
    }

    private enum DeleteTarget: Identifiable {
        case sound(CustomSound)
        case tone(CustomTone)
        case drone(CustomDrone)
        case shepard(CustomShepard)

        var id: String {
            switch self {
            case .sound(let sound): return sound.id
            case .tone(let tone): return tone.id
            case .drone(let drone): return drone.id
            case .shepard(let shepard): return shepard.id
            }
        }
    }

    var body: some View {
        PageScaffold(title: "聲音", accessory: { addButton }) {
            LazyVGrid(columns: columns, spacing: 16) {
                ForEach(SoundDef.builtin) { sound in
                    SoundCardView(sound: sound)
                }
                ForEach(customs) { custom in
                    SoundCardView(sound: repo.soundDef(for: custom))
                        .contextMenu {
                            Button("編輯".localized) { sheet = .editSound(custom) }
                            Button("刪除".localized, role: .destructive) {
                                pendingDelete = .sound(custom)
                            }
                        }
                }
                ForEach(tones) { tone in
                    SoundCardView(sound: tonesRepo.soundDef(for: tone))
                        .contextMenu {
                            Button("編輯".localized) { sheet = .editTone(tone) }
                            Button("刪除".localized, role: .destructive) {
                                pendingDelete = .tone(tone)
                            }
                        }
                }
                ForEach(drones) { drone in
                    SoundCardView(sound: dronesRepo.soundDef(for: drone))
                        .contextMenu {
                            Button("編輯".localized) { sheet = .editDrone(drone) }
                            Button("刪除".localized, role: .destructive) {
                                pendingDelete = .drone(drone)
                            }
                        }
                }
                ForEach(shepards) { shepard in
                    SoundCardView(sound: shepardsRepo.soundDef(for: shepard))
                        .contextMenu {
                            Button("編輯".localized) { sheet = .editShepard(shepard) }
                            Button("刪除".localized, role: .destructive) {
                                pendingDelete = .shepard(shepard)
                            }
                        }
                }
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
                sheet = .editSound(try repo.importSound(from: url))
                refresh()
            } catch {
                audioStore.error = "無法匯入音檔：%@".localized(error.localizedDescription)
            }
        }
        .sheet(item: $sheet) { active in
            switch active {
            case .editSound(let sound):
                CustomSoundEditView(sound: sound) { updated in
                    repo.update(updated)
                    refresh()
                }
            case .editTone(let tone):
                ToneEditView(tone: tone) { updated in
                    save(updated, isNew: false)
                }
            case .newTone:
                ToneEditView(tone: nil) { created in
                    save(created, isNew: true)
                }
            case .editDrone(let drone):
                DroneEditView(drone: drone) { updated in
                    save(updated, isNew: false)
                }
            case .newDrone:
                DroneEditView(drone: nil) { created in
                    save(created, isNew: true)
                }
            case .editShepard(let shepard):
                ShepardEditView(shepard: shepard) { updated in
                    save(updated, isNew: false)
                }
            case .newShepard:
                ShepardEditView(shepard: nil) { created in
                    save(created, isNew: true)
                }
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
                if let target = pendingDelete {
                    delete(target)
                }
                pendingDelete = nil
            }
        }
    }

    private var addButton: some View {
        AddSoundButton { kind in
            switch kind {
            case .file: importing = true
            case .tone: sheet = .newTone
            case .drone: sheet = .newDrone
            case .shepard: sheet = .newShepard
            }
        }
    }

    private func refresh() {
        customs = repo.listAll()
        tones = tonesRepo.listAll()
        drones = dronesRepo.listAll()
        shepards = shepardsRepo.listAll()
        repo.kickDownloads()
    }

    private func save(_ tone: CustomTone, isNew: Bool) {
        if isNew {
            tonesRepo.add(tone)
        } else {
            tonesRepo.update(tone)
        }
        finishSave(id: tone.id)
    }

    private func save(_ drone: CustomDrone, isNew: Bool) {
        if isNew {
            dronesRepo.add(drone)
        } else {
            dronesRepo.update(drone)
        }
        finishSave(id: drone.id)
    }

    private func save(_ shepard: CustomShepard, isNew: Bool) {
        if isNew {
            shepardsRepo.add(shepard)
        } else {
            shepardsRepo.update(shepard)
        }
        finishSave(id: shepard.id)
    }

    private func finishSave(id: String) {
        refresh()
        // Editing a voice that is currently in the mix has to swap the running
        // node; the store handles the stop/start handoff.
        audioStore.restartIfPlaying(id)
    }

    private func delete(_ target: DeleteTarget) {
        let id = target.id
        if audioStore.isPlaying(id) {
            audioStore.toggleSound(id)
        }
        if favoritesStore.isFavorite(type: .sound, refId: id) {
            favoritesStore.toggle(type: .sound, refId: id)
        }
        switch target {
        case .sound: repo.delete(id: id)
        case .tone: tonesRepo.delete(id: id)
        case .drone: dronesRepo.delete(id: id)
        case .shepard: shepardsRepo.delete(id: id)
        }
        refresh()
    }
}

/// What the "+" in the page header can add.
private enum NewSoundKind: String, CaseIterable, Identifiable {
    case file, tone, drone, shepard

    var id: String { rawValue }

    var label: String {
        switch self {
        case .file: return "匯入音檔"
        case .tone: return "自訂純音"
        case .drone: return "自訂空音"
        case .shepard: return "自訂下降音"
        }
    }
}

/// Lives in the page header rather than at the end of the grid: the grid grows
/// with every card the user adds, so a control docked to its end gets steadily
/// further out of reach — and that control's whole purpose is adding more.
///
/// A `Menu` rather than a `confirmationDialog`, because a dialog is presented
/// by the view it is attached to and opens away from the button; a menu hangs
/// off its own label.
private struct AddSoundButton: View {
    let onSelect: (NewSoundKind) -> Void

    var body: some View {
        Menu {
            ForEach(NewSoundKind.allCases) { kind in
                Button(kind.label.localized) { onSelect(kind) }
            }
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(Theme.text)
                .frame(width: 34, height: 34)
                .background(Theme.bgElevated)
                .clipShape(Circle())
                .overlay(Circle().stroke(Theme.hairline, lineWidth: 1))
        }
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
