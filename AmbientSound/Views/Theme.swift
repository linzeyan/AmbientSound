import SwiftUI

/// Ink-wash palette in two moods: 夜墨 (dark — warm ink-black night) and
/// 宣紙 (light — aged rice paper). Colors are trait-driven so the whole skin
/// follows the appearance setting / system mode. Layout metrics still follow
/// moonseal (docs/moonseal.md); only the skin is ink-wash.
enum Theme {
    static let bg = dynamic(dark: "131110", light: "ece5d3")          // 墨黑 / 宣紙
    static let bgElevated = dynamic(dark: "201c18", light: "f5efe2")  // 焦墨 / 紙面
    static let text = dynamic(dark: "e8e1d3", light: "2b2723")        // 宣紙白 / 濃墨
    static let textDim = dynamic(dark: "97907e", light: "837b6a")     // 淡墨
    static let accent = dynamic(dark: "5e7d8c", light: "46626f")      // 黛青
    static let danger = dynamic(dark: "b5452e", light: "a63a26")      // 硃砂
    static let favoriteOn = dynamic(dark: "c04a32", light: "b5452e")  // 硃砂（亮）
    static let hairline = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor.white.withAlphaComponent(0.07)
            : UIColor.black.withAlphaComponent(0.08)
    })

    static let cornerRadius: CGFloat = 12

    /// Songti carries the ink-brush feel; SwiftUI falls back to the system
    /// font silently if the face is missing, so this degrades safely.
    static func serif(_ size: CGFloat) -> Font {
        .custom("Songti TC", size: size)
    }

    /// UIKit-side color for appearance-proxy APIs (tab bar); converting the
    /// SwiftUI Color back to UIColor is not guaranteed to keep the dynamic
    /// provider, so UIKit callers take this directly.
    static let bgElevatedUI = dynamicUI(dark: "201c18", light: "f5efe2")

    private static func dynamic(dark: String, light: String) -> Color {
        Color(dynamicUI(dark: dark, light: light))
    }

    private static func dynamicUI(dark: String, light: String) -> UIColor {
        UIColor { traits in
            UIColor(Color(hex: traits.userInterfaceStyle == .dark ? dark : light))
        }
    }
}

/// Shared page scaffold: app title header + section title, on the page bg.
/// Mirrors moonseal's global <header> + per-route <h2>.
///
/// `accessory` sits on the title's baseline, for a page-level action that has
/// to stay reachable — the whole page scrolls, so anything docked to the
/// content is only reachable at the bottom of it.
struct PageScaffold<Content: View, Accessory: View>: View {
    let title: String
    var hint: String?
    let accessory: Accessory
    let content: Content

    init(title: String,
         hint: String? = nil,
         @ViewBuilder accessory: () -> Accessory,
         @ViewBuilder content: () -> Content) {
        self.title = title
        self.hint = hint
        self.accessory = accessory()
        self.content = content()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: "AmbientSound")
                    // New York (the system serif) — the Latin face that best
                    // matches Songti's bookish serifs.
                    .font(.system(size: 15, weight: .medium, design: .serif))
                    .foregroundColor(Theme.text.opacity(0.7))
                    .padding(.bottom, 16)

                HStack(alignment: .firstTextBaseline) {
                    Text(title.localized)
                        .font(Theme.serif(22).bold())
                        .foregroundColor(Theme.text)
                    Spacer()
                    accessory
                }

                if let hint {
                    Text(hint.localized)
                        .font(Theme.serif(13))
                        .foregroundColor(Theme.textDim)
                }

                content
                    .padding(.top, 12)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
        }
        // No background here: the ink backdrop is applied once per tab in
        // MainTabView, outside the PlayerBar safeAreaInset — a background at
        // this level resizes (and visibly shifts) whenever the bar toggles.
    }
}

/// Most pages have no page-level action, so they keep the two-argument form.
extension PageScaffold where Accessory == EmptyView {
    init(title: String, hint: String? = nil, @ViewBuilder content: () -> Content) {
        self.init(title: title, hint: hint, accessory: { EmptyView() }, content: content)
    }
}

/// Full-screen ink-wash backdrop; the asset carries its own light/dark
/// variants. The overflow crop anchors to the BOTTOM edge: the scenery
/// lives in the painting's lower band, and a centered crop on wider
/// screens (portrait iPad) would cut it away entirely.
struct InkBackgroundView: View {
    var body: some View {
        GeometryReader { geo in
            ZStack {
                Theme.bg
                Image("InkBackground")
                    .resizable()
                    .scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .bottom)
                    .clipped()
            }
        }
        .ignoresSafeArea()
    }
}
