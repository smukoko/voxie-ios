import SwiftUI

/// First screen: the book you're in (top-shelf hero), then Up Next, then On your radar.
/// Shows sample data until the app is connected to the Voxie server.
struct HomeView: View {
    let current = Sample.current
    let upNext = Sample.upNext
    let radar = Sample.radar

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HomeHero(current: current)

                    ShelfHeader(title: "Up Next")
                        .padding(.top, 24)
                        .padding(.bottom, 10)
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(alignment: .top, spacing: 14) {
                            ForEach(upNext) { item in
                                UpNextCard(item: item)
                            }
                        }
                        .padding(.horizontal, 20)
                    }

                    ShelfHeader(title: "On your radar")
                        .padding(.top, 28)
                        .padding(.bottom, 10)
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(spacing: 12) {
                            ForEach(radar) { book in
                                Poster(book: book)
                                    .frame(width: 118)
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                    .padding(.bottom, 32)
                }
            }
            .ignoresSafeArea(edges: .top)
            .background(Color(.systemBackground))
            .toolbar(.hidden, for: .navigationBar)
        }
    }
}

private struct HomeHero: View {
    let current: CurrentBook

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            // Cover sits in the upper part so it never runs under the title.
            StagedCover(cover: current.book.cover, coverHeight: 0.4, blurRadius: 40, coverCenterY: 0.37)
                .overlay(alignment: .bottom) {
                    LinearGradient(
                        colors: [.clear, .black.opacity(0.55), .black.opacity(0.85)],
                        startPoint: UnitPoint(x: 0.5, y: 0.45),
                        endPoint: .bottom
                    )
                }

            VStack(alignment: .leading, spacing: 8) {
                Text(current.book.title)
                    .font(.largeTitle.weight(.bold))
                    .lineLimit(2)
                Text("\(current.book.author) · \(current.chapter) · \(current.timeLeft)")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.75))

                HStack(spacing: 10) {
                    Button {
                    } label: {
                        Label("Listen", systemImage: "play.fill")
                            .font(.body.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(.white, in: Capsule())
                            .foregroundStyle(.black)
                    }
                    Button {
                    } label: {
                        Label("Read p. \(current.page)", systemImage: "book")
                            .font(.body.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(.ultraThinMaterial, in: Capsule())
                            .foregroundStyle(.white)
                    }
                }
                .buttonStyle(.plain)
                .padding(.top, 6)

                Label(current.koboNote, systemImage: "arrow.triangle.2.circlepath")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.7))
                    .padding(.top, 2)

                PageDots(count: 3, selected: 0)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 10)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
        }
        .frame(height: 600)
        .overlay(alignment: .topLeading) {
            SampleTag()
                .padding(.top, 62)
                .padding(.leading, 20)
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
    let item: UpNextItem

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            StagedCover(cover: item.book.cover, coverHeight: 0.8, blurRadius: 18)
                .frame(width: 260, height: 146)
                .overlay(alignment: .bottom) { progressBar }
                .overlay(alignment: .topTrailing) { narratingBadge }
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .padding(.bottom, 6)
            Text(item.book.title)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
            Text(item.detail)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(width: 260, alignment: .leading)
    }

    @ViewBuilder private var progressBar: some View {
        if case .listening(let progress) = item.state {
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
        if case .narrating(let progress) = item.state {
            HStack(spacing: 5) {
                ZStack {
                    Circle().stroke(.white.opacity(0.3), lineWidth: 2)
                    Circle()
                        .trim(from: 0, to: progress)
                        .stroke(.white, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                .frame(width: 12, height: 12)
                Text("\(Int((progress * 100).rounded()))%")
                    .font(.caption2.weight(.semibold).monospacedDigit())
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
}
