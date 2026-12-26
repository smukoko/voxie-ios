import SwiftUI

/// The full player: the cover over its own blurred colours, the chapter's
/// scrubber, and the controls. The transcript takes the cover's place when it is on.
struct PlayerView: View {
    @Environment(Player.self) private var player
    @Environment(\.dismiss) private var dismiss
    @State private var showChapters = false
    @AppStorage("player.transcript") private var showTranscript = true

    var body: some View {
        ZStack {
            PlayerBackdrop(image: player.cover)
            VStack(spacing: 0) {
                topBar
                if showTranscript {
                    compactTitles
                    TranscriptView()
                } else {
                    Spacer(minLength: 12)
                    cover
                    Spacer(minLength: 20)
                    titles
                }
                if let message = player.message {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.75))
                        .multilineTextAlignment(.center)
                        .padding(.top, 12)
                        .accessibilityIdentifier("player-message")
                }
                ChapterScrubber()
                    .padding(.top, 22)
                controls
                    .padding(.top, 18)
                bottomRow
                    .padding(.top, 26)
                    .padding(.bottom, 8)
            }
            .padding(.horizontal, 24)
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .sheet(isPresented: $showChapters) {
            ChapterList()
                .environment(player)
                .presentationDetents([.medium, .large])
        }
    }

    private var topBar: some View {
        HStack {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.down")
                    .font(.title3.weight(.semibold))
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Close")
            .accessibilityIdentifier("player-close")
            Spacer()
            if player.isBuffering && player.isPlaying {
                ProgressView()
                    .tint(.white)
                    .accessibilityLabel("Loading")
            }
        }
        .padding(.top, 8)
    }

    private var cover: some View {
        Group {
            if let image = player.cover {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
            } else {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(white: 0.2))
                    .aspectRatio(2.0 / 3.0, contentMode: .fit)
                    .overlay {
                        Image(systemName: "book.closed")
                            .font(.system(size: 54, weight: .light))
                            .foregroundStyle(.white.opacity(0.35))
                    }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .shadow(color: .black.opacity(0.45), radius: 24, y: 12)
        .scaleEffect(player.isPlaying ? 1 : 0.9)
        .animation(.spring(duration: 0.4), value: player.isPlaying)
        .frame(maxHeight: 340)
        .accessibilityHidden(true)
    }

    /// The cover and titles in one row, above the transcript.
    private var compactTitles: some View {
        HStack(spacing: 12) {
            Group {
                if let image = player.cover {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    Color(white: 0.3)
                }
            }
            .frame(width: 40, height: 56)
            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(player.book?.displayTitle ?? "")
                    .font(.headline)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.7))
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 4)
        .padding(.bottom, 6)
    }

    private var titles: some View {
        VStack(spacing: 4) {
            Text(player.book?.displayTitle ?? "")
                .font(.title2.weight(.bold))
                .lineLimit(2)
                .multilineTextAlignment(.center)
            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.7))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    private var subtitle: String {
        [player.chapter?.title, player.book?.author].compactMap { $0 }.filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    private var controls: some View {
        HStack {
            controlButton("backward.end.fill", size: 20, label: "Previous chapter") { player.previousChapter() }
            Spacer()
            controlButton("gobackward.15", size: 30, label: "Back 15 seconds") { player.skip(by: -Player.skipBack) }
            Spacer()
            Button {
                player.togglePlay()
            } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 46))
                    .frame(width: 72, height: 72)
                    .contentTransition(.symbolEffect(.replace))
            }
            .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
            .accessibilityIdentifier("play-pause")
            Spacer()
            controlButton("goforward.30", size: 30, label: "Forward 30 seconds") { player.skip(by: Player.skipForward) }
            Spacer()
            controlButton("forward.end.fill", size: 20, label: "Next chapter") { player.nextChapter() }
        }
        .buttonStyle(.plain)
        .disabled(!player.canPlay)
        .opacity(player.canPlay ? 1 : 0.4)
    }

    private func controlButton(_ symbol: String, size: CGFloat, label: String,
                               action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .medium))
                .frame(width: 48, height: 48)
        }
        .accessibilityLabel(label)
    }

    private var bottomRow: some View {
        HStack {
            Group {
                SpeedMenu()
                Spacer()
                SleepMenu()
            }
            .disabled(!player.canPlay)
            .opacity(player.canPlay ? 1 : 0.4)
            Spacer()
            Button {
                withAnimation(.easeInOut(duration: 0.25)) { showTranscript.toggle() }
            } label: {
                Image(systemName: showTranscript ? "quote.bubble.fill" : "quote.bubble")
                    .font(.title3)
                    .frame(width: 60, height: 36)
            }
            .accessibilityLabel("Transcript")
            .accessibilityValue(showTranscript ? "On" : "Off")
            .accessibilityIdentifier("transcript-toggle")
            Spacer()
            Button {
                showChapters = true
            } label: {
                Image(systemName: "list.bullet")
                    .font(.title3)
                    .frame(width: 60, height: 36)
            }
            .accessibilityLabel("Chapters")
            .disabled(player.chapters.isEmpty || !player.canPlay)
            .opacity(player.canPlay ? 1 : 0.4)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white.opacity(0.85))
    }
}

/// The cover's own colours, blurred, as the page.
struct PlayerBackdrop: View {
    let image: UIImage?

    var body: some View {
        GeometryReader { geo in
            Group {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .blur(radius: 70, opaque: true)
                        .overlay(Color.black.opacity(0.4))
                        .clipped()
                } else {
                    LinearGradient(colors: [Color(white: 0.25), Color(white: 0.06)],
                                   startPoint: .top, endPoint: .bottom)
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

/// The chapter's own bar: time in it and time left in it, with the book's time left under.
private struct ChapterScrubber: View {
    @Environment(Player.self) private var player
    /// Seconds into the book while a finger drags, nil otherwise.
    @State private var dragging: Double?

    var body: some View {
        let range = chapterRange
        let shown = dragging ?? player.time
        let share = range.length > 0 ? (shown - range.start) / range.length : 0
        VStack(spacing: 6) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.25))
                    Capsule().fill(.white.opacity(dragging == nil ? 0.8 : 1))
                        .frame(width: geo.size.width * min(max(share, 0), 1))
                }
                .frame(height: dragging == nil ? 6 : 10)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let x = min(max(value.location.x / geo.size.width, 0), 1)
                            dragging = range.start + x * range.length
                        }
                        .onEnded { _ in
                            if let target = dragging { player.seek(to: target) }
                            dragging = nil
                        }
                )
                .animation(.easeOut(duration: 0.15), value: dragging == nil)
            }
            .frame(height: 22)
            .disabled(!player.canPlay)

            HStack {
                Text(clockTime(shown - range.start))
                Spacer()
                Text(bookLeft(from: shown))
                    .foregroundStyle(.white.opacity(0.6))
                Spacer()
                Text("-" + clockTime(range.start + range.length - shown))
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.white.opacity(0.75))
        }
        .accessibilityElement()
        .accessibilityLabel("Position in chapter")
        .accessibilityValue("\(clockTime(shown - range.start)) of \(clockTime(range.length))")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: player.skip(by: Player.skipForward)
            case .decrement: player.skip(by: -Player.skipBack)
            @unknown default: break
            }
        }
    }

    private var chapterRange: (start: Double, length: Double) {
        if let chapter = player.chapter { return (chapter.start, max(chapter.end - chapter.start, 0)) }
        return (0, player.duration)
    }

    private func bookLeft(from seconds: Double) -> String {
        guard player.duration > 0 else { return "" }
        let left = max(player.duration - seconds, 0) / Double(player.speed)
        return "\(AppBook.formatLength(left)) left"
    }
}

private struct SpeedMenu: View {
    @Environment(Player.self) private var player

    var body: some View {
        @Bindable var player = player
        Menu {
            Picker("Speed", selection: $player.speed) {
                ForEach(Player.speeds, id: \.self) { Text(Self.label($0)).tag($0) }
            }
        } label: {
            Text(Self.label(player.speed))
                .font(.body.weight(.semibold).monospacedDigit())
                .frame(width: 60, height: 36)
        }
        .accessibilityLabel("Speed")
        .accessibilityValue(Self.label(player.speed))
    }

    static func label(_ speed: Float) -> String {
        let text = speed == speed.rounded() ? String(format: "%.0f", speed)
            : String(format: "%g", speed)
        return "\(text)×"
    }
}

private struct SleepMenu: View {
    @Environment(Player.self) private var player

    var body: some View {
        Menu {
            Button("End of chapter") { player.sleepAtEndOfChapter() }
            ForEach([60, 45, 30, 15, 5], id: \.self) { minutes in
                Button("\(minutes) minutes") { player.setSleep(minutes: minutes) }
            }
            if player.sleepTimer != .off {
                Divider()
                Button("Turn off", role: .destructive) { player.setSleep(minutes: nil) }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: player.sleepTimer == .off ? "moon.zzz" : "moon.zzz.fill")
                if player.sleepTimer != .off {
                    SleepLeft(timer: player.sleepTimer, now: player.time)
                        .font(.caption.weight(.semibold).monospacedDigit())
                }
            }
            .font(.title3)
            .frame(minWidth: 60, minHeight: 36)
        }
        .accessibilityLabel("Sleep timer")
        .accessibilityValue(player.sleepTimer == .off ? "Off" : "On")
    }
}

/// "12:04" left on a timer, or "Chapter" for the end of the chapter.
private struct SleepLeft: View {
    let timer: Player.SleepTimer
    let now: Double

    var body: some View {
        switch timer {
        case .off:
            EmptyView()
        case .at(let date):
            Text(timerInterval: Date()...max(date, Date()), countsDown: true)
        case .endOfChapter:
            Text("Chapter")
        }
    }
}

/// The book's chapters, the one heard marked; a tap plays from its start.
private struct ChapterList: View {
    @Environment(Player.self) private var player
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                List {
                    ForEach(Array(player.chapters.enumerated()), id: \.offset) { index, chapter in
                        Button {
                            player.seek(to: chapter.start)
                            if !player.isPlaying { player.play() }
                            dismiss()
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(chapter.title.isEmpty ? "Chapter \(index + 1)" : chapter.title)
                                        .font(.body.weight(index == player.chapterIndex ? .semibold : .regular))
                                    Text(AppBook.formatLength(chapter.end - chapter.start))
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if index == player.chapterIndex {
                                    Image(systemName: "speaker.wave.2.fill")
                                        .foregroundStyle(.secondary)
                                        .accessibilityLabel("Playing")
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .id(index)
                    }
                }
                .onAppear { if let index = player.chapterIndex { proxy.scrollTo(index, anchor: .center) } }
            }
            .navigationTitle("Chapters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}

/// The book playing, above the tabs; a tap opens the player.
struct MiniPlayer: View {
    @Environment(Player.self) private var player
    /// Draw its own background (below iOS 26, where there is no tab bar accessory).
    var ownBackground = false

    var body: some View {
        HStack(spacing: 12) {
            Group {
                if let image = player.cover {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    Color(white: 0.3)
                }
            }
            .frame(width: 36, height: 36)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 1) {
                Text(player.book?.displayTitle ?? "")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                if let chapter = player.chapter?.title, !chapter.isEmpty {
                    Text(chapter)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            Button {
                player.togglePlay()
            } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.title3)
                    .frame(width: 40, height: 40)
                    .contentTransition(.symbolEffect(.replace))
            }
            .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
            .disabled(!player.canPlay)
            Button {
                player.skip(by: Player.skipForward)
            } label: {
                Image(systemName: "goforward.30")
                    .font(.title3)
                    .frame(width: 40, height: 40)
            }
            .accessibilityLabel("Forward 30 seconds")
            .disabled(!player.canPlay)
        }
        .buttonStyle(.plain)
        .padding(.leading, ownBackground ? 10 : 14)
        .padding(.trailing, 6)
        .padding(.vertical, ownBackground ? 8 : 0)
        .background {
            if ownBackground {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(.regularMaterial)
                    .shadow(color: .black.opacity(0.15), radius: 10, y: 4)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { player.isPresented = true }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("mini-player")
    }
}
