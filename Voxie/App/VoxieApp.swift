import SwiftUI

@main
struct VoxieApp: App {
    /// UI tests pass `-uiAppearance dark|light` so screenshots cover both looks.
    private var forcedScheme: ColorScheme? {
        switch UserDefaults.standard.string(forKey: "uiAppearance") {
        case "dark": return .dark
        case "light": return .light
        default: return nil
        }
    }

    @State private var library = LibraryStore()
    @State private var player = Player()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(library)
                .environment(player)
                .preferredColorScheme(forcedScheme)
        }
    }
}

struct RootView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(Player.self) private var player
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var player = player
        tabs
            .withMiniPlayer(player.book != nil)
            .fullScreenCover(isPresented: $player.isPresented, onDismiss: {
                player.saveNow()
                // The hero follows the book heard last.
                Task { await library.refresh() }
            }) {
                PlayerView()
                    .environment(player)
            }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active { player.saveNow() }
            }
    }

    private var tabs: some View {
        TabView {
            Tab("Home", systemImage: "play.house") {
                HomeView()
            }
            Tab("Library", systemImage: "books.vertical") {
                PlaceholderScreen(title: "Library")
            }
            Tab("Radar", systemImage: "dot.radiowaves.left.and.right") {
                PlaceholderScreen(title: "Radar")
            }
            Tab(role: .search) {
                PlaceholderScreen(title: "Search")
            }
        }
    }
}

private extension View {
    /// The book playing, above the tabs: the tab bar's own accessory on iOS 26,
    /// a floating bar above it before.
    @ViewBuilder func withMiniPlayer(_ show: Bool) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            if show {
                tabViewBottomAccessory { MiniPlayer() }
            } else {
                self
            }
        } else {
            legacyMiniPlayer(show)
        }
        #else
        legacyMiniPlayer(show)
        #endif
    }

    func legacyMiniPlayer(_ show: Bool) -> some View {
        overlay(alignment: .bottom) {
            if show {
                MiniPlayer(ownBackground: true)
                    .padding(.horizontal, 10)
                    // Above the tab bar (49 pt).
                    .padding(.bottom, 55)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }
}
