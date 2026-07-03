import SwiftUI

/// Library route (moonseal Library.svelte): favorites + recents, tap to play.
struct LibraryView: View {
    @EnvironmentObject private var audioStore: AudioStore
    @EnvironmentObject private var favoritesStore: FavoritesStore

    private let recentsRepo = RecentsRepo()
    private let customSounds = CustomSoundsRepo()
    @State private var recents: [RecentEntry] = []

    var body: some View {
        PageScaffold(title: "收藏") {
            VStack(alignment: .leading, spacing: 8) {
                if visibleFavorites.isEmpty {
                    Text("還沒有收藏".localized)
                        .font(Theme.serif(15))
                        .foregroundColor(Theme.textDim)
                } else {
                    ForEach(visibleFavorites) { favorite in
                        LibraryRowView(name: soundName(favorite.refId)) {
                            play(type: favorite.type, refId: favorite.refId)
                        }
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
                        LibraryRowView(name: soundName(recent.refId)) {
                            play(type: recent.type, refId: recent.refId)
                        }
                    }
                }
            }
        }
        .onAppear(perform: refresh)
        .onReceive(NotificationCenter.default.publisher(for: CloudSync.didApplyRemoteChanges)) { _ in
            refresh()
        }
    }

    /// Rows whose sound no longer exists (a deleted custom sound) are hidden.
    private var visibleFavorites: [Favorite] {
        favoritesStore.favorites.filter { resolvable($0.refId) }
    }

    private func refresh() {
        recents = recentsRepo.listRecent().filter { resolvable($0.refId) }
    }

    private func resolvable(_ refId: String) -> Bool {
        SoundDef.byId(refId) != nil || customSounds.byId(refId) != nil
    }

    private func soundName(_ refId: String) -> String {
        (SoundDef.byId(refId) ?? customSounds.soundDef(id: refId))
            .map { $0.name.localized } ?? refId
    }

    private func play(type: RefType, refId: String) {
        switch type {
        case .sound:
            audioStore.toggleSound(refId)
        case .story, .mix:
            break // legacy types; repos no longer surface them
        }
        refresh()
    }
}

private struct LibraryRowView: View {
    let name: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Text("聲音".localized)
                    .font(Theme.serif(11))
                    .foregroundColor(Theme.textDim)
                Text(name)
                    .foregroundColor(Theme.text)
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Theme.bgElevated)
            .cornerRadius(10)
        }
        .buttonStyle(.plain)
    }
}
