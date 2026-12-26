import SwiftUI

/// The book's text in place of lyrics: what has been said in this sentence is
/// bright, the rest waits. It follows the narrator until a finger scrolls it.
struct TranscriptView: View {
    @Environment(Player.self) private var player
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The line and word heard now.
    @State private var line: Int?
    @State private var word: Int?
    @State private var following = true

    var body: some View {
        Group {
            switch player.transcript.state {
            case .none:
                note("This book has no transcript.")
            case .loading:
                ProgressView("Loading the text")
                    .tint(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed(let reason):
                VStack(spacing: 14) {
                    Text(reason).multilineTextAlignment(.center)
                    Button("Try again") { player.loadTranscript() }
                        .buttonStyle(.bordered)
                }
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.75))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .ready(let transcript):
                text(transcript)
            }
        }
        .task(id: player.book?.libId) { player.loadTranscript() }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(.white.opacity(0.75))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func text(_ transcript: Transcript) -> some View {
        let chapter = player.chapter
        let lines = transcript.lines(from: chapter?.start ?? 0, to: chapter?.end ?? .infinity)
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(lines) { item in
                        TranscriptLine(line: item, spoken: item.id == line ? word : nil, isCurrent: item.id == line) {
                            player.seek(to: item.start)
                            if !player.isPlaying { player.play() }
                            following = true
                        }
                        .equatable()
                        .id(item.id)
                    }
                }
                .padding(.top, 24)
                .padding(.bottom, 220)
            }
            .scrollIndicators(.hidden)
            .mask {
                LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.06),
                                       .init(color: .black, location: 0.82), .init(color: .clear, location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
            .overlay {
                if lines.isEmpty { note("This part of the book has no text.") }
            }
            .overlay(alignment: .bottom) {
                if !following {
                    Button {
                        following = true
                        scroll(proxy)
                    } label: {
                        Label("Back to the narrator", systemImage: "arrow.uturn.backward")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(.ultraThinMaterial, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("transcript-follow")
                    .padding(.bottom, 6)
                    .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.2), value: following)
            .onScrollPhaseChange { _, phase in
                if phase == .interacting { following = false }
            }
            .onChange(of: line) { if following { scroll(proxy) } }
            .onChange(of: lines.first?.id) {
                // Another chapter: its text starts fresh.
                following = true
                scroll(proxy, animated: false)
            }
            // The player ticks twice a second, words change faster: look 20 times a
            // second, and redraw only when the word is another one.
            .task(id: Watch(transcript: transcript.lines.count, book: player.book?.libId, active: scenePhase == .active)) {
                guard scenePhase == .active else { return }
                find(in: transcript)
                scroll(proxy, animated: false)
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(50))
                    find(in: transcript)
                }
            }
        }
        .accessibilityIdentifier("transcript")
    }

    private struct Watch: Equatable {
        let transcript: Int
        let book: String?
        let active: Bool
    }

    private func find(in transcript: Transcript) {
        let now = player.preciseTime
        let newLine = transcript.lineIndex(at: now)
        let newWord = newLine.flatMap { Transcript.wordIndex(in: transcript.lines[$0], at: now) }
        if newLine != line { line = newLine }
        if newWord != word { word = newWord }
    }

    private func scroll(_ proxy: ScrollViewProxy, animated: Bool = true) {
        guard let line else { return }
        let place = UnitPoint(x: 0, y: 0.16)
        if animated, !reduceMotion {
            withAnimation(.easeInOut(duration: 0.45)) { proxy.scrollTo(line, anchor: place) }
        } else {
            proxy.scrollTo(line, anchor: place)
        }
    }
}

private struct TranscriptLine: View, Equatable {
    let line: Transcript.Line
    let spoken: Int?
    let isCurrent: Bool
    let play: () -> Void

    @Environment(\.colorSchemeContrast) private var contrast
    @ScaledMetric(relativeTo: .title2) private var size: CGFloat = 25

    nonisolated static func == (a: Self, b: Self) -> Bool {
        a.line == b.line && a.spoken == b.spoken && a.isCurrent == b.isCurrent
    }

    var body: some View {
        Button(action: play) {
            Text(styled)
                .font(.system(size: line.isHeading ? size * 1.15 : size, weight: .bold))
                .tracking(-0.4)
                .lineSpacing(2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.top, line.opensParagraph ? 26 : 10)
        .accessibilityLabel(line.text)
        .accessibilityHint("Plays from here")
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }

    private var styled: AttributedString {
        let waiting = Color.white.opacity(contrast == .increased ? 0.7 : 0.42)
        guard isCurrent, let spoken else {
            var text = AttributedString(line.text)
            text.foregroundColor = waiting
            return text
        }
        var said = AttributedString(line.words[...spoken].map(\.text).joined(separator: " "))
        said.foregroundColor = .white
        var rest = AttributedString(line.words[(spoken + 1)...].map { " " + $0.text }.joined())
        rest.foregroundColor = waiting
        return said + rest
    }
}
