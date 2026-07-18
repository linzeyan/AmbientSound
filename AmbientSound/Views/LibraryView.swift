import SwiftUI

/// Library route (moonseal Library.svelte): favorites + recents, tap to play.
struct LibraryView: View {
    @EnvironmentObject private var audioStore: AudioStore
    @EnvironmentObject private var favoritesStore: FavoritesStore

    private let recentsRepo = RecentsRepo()
    private let customSounds = CustomSoundsRepo()
    private let mixesRepo = MixesRepo()
    @State private var recents: [RecentEntry] = []
    @State private var mixes: [SavedMix] = []
    @State private var editingMix: SavedMix?

    var body: some View {
        PageScaffold(title: "收藏") {
            VStack(alignment: .leading, spacing: 8) {
                if visibleFavorites.isEmpty {
                    Text("還沒有收藏".localized)
                        .font(Theme.serif(15))
                        .foregroundColor(Theme.textDim)
                } else {
                    ForEach(visibleFavorites) { favorite in
                        favoriteRow(favorite)
                    }
                }

                Text("最近播放".localized)
                    .font(Theme.serif(18).bold())
                    .foregroundColor(Theme.text)
                    .padding(.top, 20)
                    .padding(.bottom, 4)

                if recents.isEmpty {
                    Text("尚未播放任何聲音".localized)
                        .font(Theme.serif(15))
                        .foregroundColor(Theme.textDim)
                } else {
                    ForEach(recents) { recent in
                        LibraryRowView(tag: "聲音", name: soundName(recent.refId)) {
                            audioStore.toggleSound(recent.refId)
                            refresh()
                        }
                    }
                }
            }
        }
        .onAppear(perform: refresh)
        .onReceive(NotificationCenter.default.publisher(for: CloudSync.didApplyRemoteChanges)) { _ in
            refresh()
        }
        .sheet(item: $editingMix) { mix in
            MixEditView(mix: mix) { updated in
                mixesRepo.update(updated)
                refresh()
            }
        }
    }

    @ViewBuilder
    private func favoriteRow(_ favorite: Favorite) -> some View {
        switch favorite.type {
        case .mix:
            let mix = mixes.first { $0.id == favorite.refId }
            LibraryRowView(
                tag: "組合",
                name: mix?.name ?? "",
                onEdit: { editingMix = mix },
                onRemove: { removeMix(favorite) }
            ) {
                if let mix { audioStore.playMix(mix.tracks) }
                refresh()
            }
        default:
            LibraryRowView(
                tag: "聲音",
                name: soundName(favorite.refId),
                onRemove: { favoritesStore.remove(id: favorite.id) }
            ) {
                audioStore.toggleSound(favorite.refId)
                refresh()
            }
        }
    }

    /// Rows whose target no longer exists (a deleted custom sound, an
    /// unsynced mix) are hidden.
    private var visibleFavorites: [Favorite] {
        favoritesStore.favorites.filter { favorite in
            switch favorite.type {
            case .mix: return mixes.contains { $0.id == favorite.refId }
            default: return resolvableSound(favorite.refId)
            }
        }
    }

    private func refresh() {
        recents = recentsRepo.listRecent().filter { resolvableSound($0.refId) }
        mixes = mixesRepo.listAll()
    }

    /// Favorites are the only surface for saved mixes, so un-favoriting one
    /// also deletes the mix itself (otherwise it would linger unreachable).
    private func removeMix(_ favorite: Favorite) {
        favoritesStore.remove(id: favorite.id)
        mixesRepo.delete(id: favorite.refId)
        refresh()
    }

    private func resolvableSound(_ refId: String) -> Bool {
        SoundDef.byId(refId) != nil || customSounds.byId(refId) != nil
    }

    private func soundName(_ refId: String) -> String {
        (SoundDef.byId(refId) ?? customSounds.soundDef(id: refId))
            .map { $0.name.localized } ?? refId
    }
}

private struct LibraryRowView: View {
    let tag: String
    let name: String
    /// Mixes pass an edit handler, which renders the trailing pencil.
    var onEdit: (() -> Void)? = nil
    /// Favorites pass a removal handler, which renders the trailing heart;
    /// recents rows have none.
    var onRemove: (() -> Void)? = nil
    let action: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: action) {
                HStack(spacing: 12) {
                    Text(tag.localized)
                        .font(Theme.serif(11))
                        .foregroundColor(Theme.textDim)
                    Text(name)
                        .foregroundColor(Theme.text)
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if let onEdit {
                Button(action: onEdit) {
                    Image(systemName: "pencil")
                        .font(.system(size: 15))
                        .foregroundColor(Theme.textDim)
                        .padding(6)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("編輯組合".localized)
            }

            if let onRemove {
                Button(action: onRemove) {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 15))
                        .foregroundColor(Theme.favoriteOn)
                        .padding(6)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("取消收藏".localized)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Theme.bgElevated)
        .cornerRadius(10)
    }
}
