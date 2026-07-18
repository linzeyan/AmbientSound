import SwiftUI

/// 4-tab shell: 首頁 / 混音 / 我的 / 設定.
struct MainTabView: View {
    @EnvironmentObject private var audioStore: AudioStore

    init() {
        // Match the moonseal elevated bar; default translucent bar washes
        // out over the themed background.
        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = Theme.bgElevatedUI
        UITabBar.appearance().standardAppearance = appearance
        UITabBar.appearance().scrollEdgeAppearance = appearance
    }

    var body: some View {
        TabView {
            HomeView()
                .withPlayerBar()
                .tabItem { Label("首頁".localized, systemImage: "house.fill") }

            MixerView()
                .withPlayerBar()
                .tabItem { Label("混音".localized, systemImage: "slider.horizontal.3") }

            LibraryView()
                .withPlayerBar()
                .tabItem { Label("我的".localized, systemImage: "person.fill") }

            SettingsView()
                .withPlayerBar()
                .tabItem { Label("設定".localized, systemImage: "gearshape.fill") }
        }
        .tint(Theme.text)
        .overlay(alignment: .top) {
            if let message = audioStore.error {
                ToastView(message: message)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .task {
                        try? await Task.sleep(nanoseconds: 3_000_000_000)
                        audioStore.error = nil
                    }
            }
        }
        .animation(.easeOut(duration: 0.25), value: audioStore.error)
    }
}

/// Ink-style toast (moonseal Task 26's Toast, restyled): auto-dismisses,
/// tap to dismiss early.
private struct ToastView: View {
    let message: String
    @EnvironmentObject private var audioStore: AudioStore

    var body: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(Theme.danger)
                .frame(width: 8, height: 8)
            Text(message)
                .font(Theme.serif(13))
                .foregroundColor(Theme.text)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Theme.bgElevated)
        .clipShape(Capsule())
        .overlay(Capsule().stroke(Theme.hairline, lineWidth: 1))
        .shadow(color: .black.opacity(0.4), radius: 12, y: 4)
        .padding(.top, 8)
        .onTapGesture { audioStore.error = nil }
        .accessibilityAddTraits(.isStaticText)
    }
}

private extension View {
    /// Docks the global PlayerBar between the page content and the tab bar.
    /// Applied per tab because a TabView-level inset would cover the bar.
    /// The ink backdrop sits outside the inset: its frame ignores the bar
    /// appearing/disappearing, so the scenery never jumps.
    func withPlayerBar() -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            PlayerBarView()
        }
        .background { InkBackgroundView() }
    }
}
