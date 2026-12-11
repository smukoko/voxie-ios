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

    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(forcedScheme)
        }
    }
}

struct RootView: View {
    var body: some View {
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
