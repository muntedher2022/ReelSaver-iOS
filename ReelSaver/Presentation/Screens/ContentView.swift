import SwiftUI

struct ContentView: View {
    @StateObject private var viewModel = MainViewModel()
    @Environment(\.colorScheme) private var systemScheme
    @Environment(\.scenePhase) private var scenePhase
    @State private var selectedTab: Int = 0

    private var isDark: Bool {
        switch viewModel.themeMode {
        case .dark: return true
        case .light: return false
        case .system: return systemScheme == .dark
        }
    }

    private var preferredScheme: ColorScheme? {
        switch viewModel.themeMode {
        case .dark: return .dark
        case .light: return .light
        case .system: return nil
        }
    }

    private var activeCount: Int {
        viewModel.downloadManager.items.filter { $0.status == .queued || $0.status == .downloading }.count
    }

    var body: some View {
        let palette = AppPalette(isDark: isDark)
        let l10n = viewModel.l10n

        ZStack(alignment: .bottom) {
            TabView(selection: $selectedTab) {
                NavigationStack {
                    HomeView(viewModel: viewModel, palette: palette, l10n: l10n)
                        .navigationTitle(l10n.appName)
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar { themeToggleToolbar(palette: palette) }
                }
                .tabItem {
                    Label(l10n.navHome, systemImage: "house.fill")
                }
                .tag(0)

                NavigationStack {
                    DownloadsView(viewModel: viewModel, palette: palette, l10n: l10n)
                        .navigationTitle(l10n.downloadsTitle)
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar { themeToggleToolbar(palette: palette) }
                }
                .tabItem {
                    Label(l10n.navDownloads, systemImage: "arrow.down.circle.fill")
                }
                .badge(activeCount)
                .tag(1)

                NavigationStack {
                    SettingsView(viewModel: viewModel, palette: palette, l10n: l10n)
                        .navigationTitle(l10n.settingsTitle)
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar { themeToggleToolbar(palette: palette) }
                }
                .tabItem {
                    Label(l10n.navSettings, systemImage: "gearshape.fill")
                }
                .tag(2)
            }
            .tint(palette.primary)

            if let toast = viewModel.toastMessage {
                Text(toast)
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(Color(hex: 0x0F172A).opacity(0.92)))
                    .padding(.bottom, 70)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .preferredColorScheme(preferredScheme)
        .environment(\.layoutDirection, l10n.layoutDirection)
        .sheet(item: $viewModel.playingItem) { item in
            VideoPlayerSheet(
                title: item.title,
                fileURL: viewModel.downloadManager.localFileURL(for: item),
                palette: palette,
                l10n: l10n,
                onDismiss: { viewModel.playingItem = nil }
            )
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                viewModel.inspectClipboard()
            }
        }
        .onAppear {
            viewModel.inspectClipboard()
        }
    }

    @ToolbarContentBuilder
    private func themeToggleToolbar(palette: AppPalette) -> some ToolbarContent {
        ToolbarItem(placement: .navigationBarTrailing) {
            Button {
                withAnimation(.easeInOut(duration: 0.25)) {
                    viewModel.toggleThemeQuick(isCurrentlyDark: isDark)
                }
            } label: {
                Image(systemName: isDark ? "sun.max.fill" : "moon.fill")
                    .foregroundColor(palette.primary)
            }
        }
    }
}
