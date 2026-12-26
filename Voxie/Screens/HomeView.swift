import SwiftUI

/// What the hero shows, from the gateway or from sample data.
struct HeroModel {
    let title: String
    let subtitle: String
    let image: UIImage?
    let canListen: Bool
    let readLabel: String
    let note: String?
}

/// One card of the Up Next row.
struct ShelfCard: Identifiable {
    let id: String
    let title: String
    let detail: String
    let image: UIImage?
    /// Share listened or read, drawn as a bar.
    let progress: Double?
    /// Narration under way; a share when it is known.
    let narrating: Bool
    let narratingShare: Double?
}

/// First screen: the book you're in (top-shelf hero), then Up Next, then On your radar.
struct HomeView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(Player.self) private var player
    @State private var showSignIn = false

    var body: some View {
        NavigationStack {
            content
                .toolbar(.hidden, for: .navigationBar)
                .sheet(isPresented: $showSignIn) { SignInView().environment(library) }
        }
        .task {
            if library.account != nil { await library.refresh() }
        }
    }

    @ViewBuilder private var content: some View {
        switch library.state {
        case .signedOut:
            HomeShelf(hero: Sample.hero, upNext: Sample.cards, radar: Sample.radarPosters,
                      isSample: true, radarIsSample: true,
                      onListen: { player.open(Sample.audioBook, cover: Sample.hero.image, account: nil) },
                      onConnect: { showSignIn = true })
        case .loading:
            ProgressView("Loading your books")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let message):
            ContentUnavailableView {
                Label("Can't reach your server", systemImage: "wifi.exclamationmark")
            } description: {
                Text(message)
            } actions: {
                Button("Try again") { Task { await library.refresh() } }
                    .buttonStyle(.borderedProminent)
                Button("Sign out", role: .destructive) { library.signOut() }
            }
        case .loaded(let books) where books.isEmpty:
            ContentUnavailableView("No books yet", systemImage: "books.vertical",
                                   description: Text("Books you add to Voxie appear here."))
        case .loaded(let books):
            HomeShelf(hero: hero(for: books[0]),
                      upNext: books.dropFirst().prefix(12).map(card(for:)),
                      radar: Sample.radarPosters,
                      isSample: false, radarIsSample: true,
                      onListen: { listen(to: books[0]) },
                      onCard: { id in
                          if let book = books.first(where: { $0.libId == id }), book.canPlay { listen(to: book) }
                      },
                      onRefresh: { await library.refresh() },
                      onSignOut: { library.signOut() })
        }
    }

    private func listen(to book: AppBook) {
        player.open(book, cover: library.covers[book.libId], account: library.account)
    }

    private func hero(for book: AppBook) -> HeroModel {
        var subtitle: [String] = []
        if let author = book.author, !author.isEmpty { subtitle.append(author) }
        if let percent = book.percentRead, percent > 0 { subtitle.append("\(percent)% read") }
        if book.hasAudio, let duration = book.duration { subtitle.append(AppBook.formatLength(duration)) }
        if book.audioState == "pending" { subtitle.append("Narrating") }
        return HeroModel(title: book.displayTitle,
                         subtitle: subtitle.joined(separator: " · "),
                         image: library.covers[book.libId],
                         canListen: book.canPlay,
                         readLabel: "Read",
                         note: book.syncNote())
    }

    private func card(for book: AppBook) -> ShelfCard {
        let share = book.progress?.percentage
        return ShelfCard(id: book.libId,
                         title: book.displayTitle,
                         detail: book.shelfDetail,
                         image: library.covers[book.libId],
                         progress: (share ?? 0) > 0 && (share ?? 1) < 1 ? share : nil,
                         narrating: book.audioState == "pending",
                         narratingShare: nil)
    }
}

/// The scrolling page itself, the same for sample and real books.
private struct HomeShelf: View {
    let hero: HeroModel
    let upNext: [ShelfCard]
    let radar: [(label: String, image: UIImage?)]
    let isSample: Bool
    let radarIsSample: Bool
    var onListen: (() -> Void)? = nil
    var onCard: ((String) -> Void)? = nil
    var onConnect: (() -> Void)? = nil
    var onRefresh: (() async -> Void)? = nil
    var onSignOut: (() -> Void)? = nil

    /// Height of the hero.
    static let heroHeight: CGFloat = 600
    @State private var pastHero = false

    var body: some View {
        ZStack(alignment: .top) {
            shelf
            // Past the hero the clock would sit bare over the shelves: a blurred
            // strip behind the status bar, as under a navigation bar.
            Color.clear
                .frame(height: 0)
                .background(.bar, ignoresSafeAreaEdges: .top)
                .opacity(pastHero ? 1 : 0)
                .allowsHitTesting(false)
        }
    }

    private var shelf: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HomeHero(hero: hero, isSample: isSample, onListen: onListen,
                         onRefresh: onRefresh, onSignOut: onSignOut)

                if let onConnect {
                    ConnectCard(action: onConnect)
                        .padding(.horizontal, 20)
                        .padding(.top, 20)
                }

                if !upNext.isEmpty {
                    ShelfHeader(title: "Up Next")
                        .padding(.top, 24)
                        .padding(.bottom, 10)
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(alignment: .top, spacing: 14) {
                            ForEach(upNext) { card in
                                Button { onCard?(card.id) } label: { UpNextCard(card: card) }
                                    .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                }

                ShelfHeader(title: "On your radar", note: radarIsSample && !isSample ? "Sample" : nil)
                    .padding(.top, 28)
                    .padding(.bottom, 10)
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 12) {
                        ForEach(radar.indices, id: \.self) { index in
                            Poster(image: radar[index].image, label: radar[index].label)
                                .frame(width: 118)
                        }
                    }
                    .padding(.horizontal, 20)
                }
                .padding(.bottom, 32)
            }
        }
        // Room for the mini player above the tab bar.
        .contentMargins(.bottom, 64, for: .scrollContent)
        .ignoresSafeArea(edges: .top)
        .background(Color(.systemBackground))
        .refreshable { await onRefresh?() }
        .onScrollGeometryChange(for: Bool.self) { geometry in
            // As soon as anything scrolls under the clock, as a navigation bar
            // appears on scroll. A short page never reaches the hero's bottom.
            geometry.contentOffset.y > 40
        } action: { _, isPast in
            withAnimation(.easeInOut(duration: 0.2)) { pastHero = isPast }
        }
    }
}

private struct ConnectCard: View {
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("These are sample books")
                .font(.headline)
            Text("Connect to your Voxie server to see your own.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button("Connect", action: action)
                .buttonStyle(.borderedProminent)
                .padding(.top, 6)
                .accessibilityIdentifier("connect")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

private struct HomeHero: View {
    let hero: HeroModel
    let isSample: Bool
    var onListen: (() -> Void)?
    var onRefresh: (() async -> Void)?
    var onSignOut: (() -> Void)?

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            // Cover sits in the upper part so it never runs under the title.
            StagedCover(image: hero.image, title: hero.title,
                        coverHeight: 0.4, blurRadius: 40, coverCenterY: 0.37)
                .overlay(alignment: .bottom) {
                    LinearGradient(
                        colors: [.clear, .black.opacity(0.55), .black.opacity(0.85)],
                        startPoint: UnitPoint(x: 0.5, y: 0.45),
                        endPoint: .bottom
                    )
                }

            VStack(alignment: .leading, spacing: 8) {
                Text(hero.title)
                    .font(.largeTitle.weight(.bold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                if !hero.subtitle.isEmpty {
                    Text(hero.subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.75))
                }

                HStack(spacing: 10) {
                    if hero.canListen {
                        Button {
                            onListen?()
                        } label: {
                            Label("Listen", systemImage: "play.fill")
                                .font(.body.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(.white, in: Capsule())
                                .foregroundStyle(.black)
                        }
                        .accessibilityIdentifier("listen")
                    }
                    Button {
                    } label: {
                        Label(hero.readLabel, systemImage: "book")
                            .font(.body.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(.ultraThinMaterial, in: Capsule())
                            .foregroundStyle(.white)
                    }
                }
                .buttonStyle(.plain)
                .padding(.top, 6)

                if let note = hero.note {
                    Label(note, systemImage: "arrow.triangle.2.circlepath")
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.7))
                        .padding(.top, 2)
                }

                PageDots(count: 3, selected: 0)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 10)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
        }
        .frame(height: HomeShelf.heroHeight)
        .overlay(alignment: .top) {
            HStack {
                if isSample { SampleTag() }
                Spacer()
                if let onSignOut {
                    Menu {
                        if let onRefresh {
                            Button("Refresh", systemImage: "arrow.clockwise") { Task { await onRefresh() } }
                        }
                        Button("Sign out", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                            onSignOut()
                        }
                    } label: {
                        Image(systemName: "person.crop.circle")
                            .font(.title2)
                            .foregroundStyle(.white)
                            .padding(6)
                            .background(.ultraThinMaterial, in: Circle())
                    }
                    .accessibilityLabel("Account")
                }
            }
            .padding(.top, 62)
            .padding(.horizontal, 20)
        }
        .environment(\.colorScheme, .dark)
    }
}

private struct PageDots: View {
    let count: Int
    let selected: Int

    var body: some View {
        HStack(spacing: 7) {
            ForEach(0..<count, id: \.self) { index in
                Circle()
                    .fill(.white.opacity(index == selected ? 0.95 : 0.35))
                    .frame(width: 6, height: 6)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct UpNextCard: View {
    let card: ShelfCard

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            StagedCover(image: card.image, title: card.title, coverHeight: 0.8, blurRadius: 18)
                .frame(width: 260, height: 146)
                .overlay(alignment: .bottom) { progressBar }
                .overlay(alignment: .topTrailing) { narratingBadge }
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .padding(.bottom, 6)
            Text(card.title)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
            Text(card.detail)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(width: 260, alignment: .leading)
    }

    @ViewBuilder private var progressBar: some View {
        if let progress = card.progress {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.3))
                    Capsule().fill(.white).frame(width: geo.size.width * progress)
                }
            }
            .frame(height: 4)
            .padding(.horizontal, 12)
            .padding(.bottom, 10)
        }
    }

    @ViewBuilder private var narratingBadge: some View {
        if card.narrating {
            HStack(spacing: 5) {
                if let share = card.narratingShare {
                    ZStack {
                        Circle().stroke(.white.opacity(0.3), lineWidth: 2)
                        Circle()
                            .trim(from: 0, to: share)
                            .stroke(.white, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                    }
                    .frame(width: 12, height: 12)
                    Text("\(Int((share * 100).rounded()))%")
                        .font(.caption2.weight(.semibold).monospacedDigit())
                } else {
                    Text("Narrating")
                        .font(.caption2.weight(.semibold))
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(.ultraThinMaterial, in: Capsule())
            .environment(\.colorScheme, .dark)
            .padding(8)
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

#Preview {
    HomeView()
        .environment(LibraryStore())
        .environment(Player())
}
