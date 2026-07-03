import SwiftUI

/// Square sound card (moonseal SoundCard.svelte): tap toggles playback,
/// heart in the corner toggles favorite.
struct SoundCardView: View {
    let sound: SoundDef
    @EnvironmentObject private var audioStore: AudioStore
    @EnvironmentObject private var favoritesStore: FavoritesStore

    private var active: Bool { audioStore.isPlaying(sound.id) }
    private var favored: Bool { favoritesStore.isFavorite(type: .sound, refId: sound.id) }

    var body: some View {
        Button {
            audioStore.toggleSound(sound.id)
        } label: {
            // A greedy Color sized by aspectRatio keeps the card square at
            // full column width (a bare VStack would shrink to its content).
            (active ? Theme.accent : Theme.bgElevated)
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    VStack(spacing: 10) {
                        Text(sound.glyph)
                            .font(Theme.serif(52))
                            .opacity(active ? 0.95 : 0.8)
                        Text(sound.name.localized)
                            .font(Theme.serif(14))
                            .opacity(0.8)
                    }
                }
                .foregroundColor(active ? Color(hex: "f2ecdf") : Theme.text)
                .cornerRadius(Theme.cornerRadius)
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.cornerRadius)
                        .stroke(Theme.hairline, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(sound.name.localized)
        .accessibilityValue(active ? "播放中".localized : "已停止".localized)
        .overlay(alignment: .topTrailing) {
            Button {
                favoritesStore.toggle(type: .sound, refId: sound.id)
            } label: {
                Image(systemName: favored ? "heart.fill" : "heart")
                    .font(.system(size: 15))
                    .foregroundColor(favored ? Theme.favoriteOn : Theme.textDim)
                    .padding(10)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(favored ? "取消收藏".localized : "加入收藏".localized)
        }
        .animation(.easeOut(duration: 0.2), value: active)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}
