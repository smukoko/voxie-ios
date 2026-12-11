import SwiftUI

/// First screen. For now a shell that proves the build pipeline;
/// the real top-shelf hero, Up Next and radar rows come next.
struct HomeView: View {
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Sample")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text("Nothing here yet")
                        .font(.title2.weight(.bold))
                    Text("Your books will appear here once the app is connected to your Voxie server.")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
            }
            .navigationTitle("Home")
        }
    }
}

struct PlaceholderScreen: View {
    let title: String

    var body: some View {
        NavigationStack {
            ContentUnavailableView(title, systemImage: "book.closed", description: Text("Not built yet"))
                .navigationTitle(title)
        }
    }
}
