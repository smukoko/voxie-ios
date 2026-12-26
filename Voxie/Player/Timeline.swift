import Foundation

/// A book's audio as one line of seconds, cut into chapter files.
/// Pure arithmetic, so the player's jumps between files can be tested.
struct Timeline: Equatable {
    let tracks: [AppBook.Track]
    let chapters: [AppBook.Chapter]

    var duration: Double { tracks.last?.end ?? chapters.last?.end ?? 0 }

    /// The file that plays `seconds` of the book; the last one past the end.
    func trackIndex(at seconds: Double) -> Int {
        guard !tracks.isEmpty else { return 0 }
        return tracks.lastIndex { $0.start <= seconds } ?? 0
    }

    /// Seconds into the book -> (file, seconds into that file).
    func locate(_ seconds: Double) -> (index: Int, offset: Double) {
        let clamped = min(max(seconds, 0), duration)
        let index = trackIndex(at: clamped)
        guard tracks.indices.contains(index) else { return (0, clamped) }
        return (index, max(0, clamped - tracks[index].start))
    }

    /// The chapter heard at `seconds`.
    func chapterIndex(at seconds: Double) -> Int? {
        guard !chapters.isEmpty else { return nil }
        return chapters.lastIndex { $0.start <= seconds } ?? 0
    }

    func chapter(at seconds: Double) -> AppBook.Chapter? {
        chapterIndex(at: seconds).map { chapters[$0] }
    }

    /// Back to the chapter's start, or to the one before when within its first seconds.
    func previousChapterStart(from seconds: Double, grace: Double = 3) -> Double {
        guard let index = chapterIndex(at: seconds) else { return 0 }
        if seconds - chapters[index].start > grace || index == 0 { return chapters[index].start }
        return chapters[index - 1].start
    }

    func nextChapterStart(from seconds: Double) -> Double? {
        guard let index = chapterIndex(at: seconds), index + 1 < chapters.count else { return nil }
        return chapters[index + 1].start
    }
}

/// "1:05", "1:02:09".
func clockTime(_ seconds: Double) -> String {
    let total = Int(max(0, seconds).rounded(.down))
    let h = total / 3600, m = (total % 3600) / 60, s = total % 60
    return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
}
