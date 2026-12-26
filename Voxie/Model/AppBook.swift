import Foundation

/// One book as the Voxie gateway's `GET /app/books` gives it
/// (libra-sync `core/app_books.py`, documented in `docs/SYNC_FORMAT.md`).
struct AppBook: Codable, Identifiable, Hashable {
    struct Chapter: Codable, Hashable {
        let title: String
        /// Seconds from the start of the whole book.
        let start: Double
        let end: Double
    }

    /// One chapter file the phone can play: its URL on the gateway and its place in the book.
    struct Track: Codable, Hashable {
        let url: String
        let start: Double
        let end: Double
    }

    struct Progress: Codable, Hashable {
        /// Share of the book read, 0...1.
        let percentage: Double?
        /// "yyyy-MM-dd HH:mm:ss", UTC.
        let updatedAt: String?
        /// Where the place was last set: "kobo", "abs", "phone".
        let source: String?

        enum CodingKeys: String, CodingKey {
            case percentage
            case updatedAt = "updated_at"
            case source
        }
    }

    let libId: String
    let title: String?
    let author: String?
    /// none = ebook only, pending = narration queued, ready, failed.
    let audioState: String
    /// Length of the audiobook in seconds; nil without audio.
    let duration: Double?
    let chapters: [Chapter]
    let progress: Progress?
    /// Path of the cover on the gateway, e.g. "/app/books/LBR-.../cover".
    let cover: String
    /// Chapter files to play; nil from a gateway older than the player routes.
    let tracks: [Track]?

    var id: String { libId }

    enum CodingKeys: String, CodingKey {
        case libId = "lib_id"
        case title, author
        case audioState = "audio_state"
        case duration, chapters, progress, cover, tracks
    }
}

struct BookList: Codable {
    let books: [AppBook]
}

extension AppBook {
    var displayTitle: String { title?.isEmpty == false ? title! : "Untitled" }

    var hasAudio: Bool { audioState == "ready" && (duration ?? 0) > 0 }

    /// The phone can play it: narrated, and the gateway offers its files.
    var canPlay: Bool { hasAudio && !(tracks ?? []).isEmpty }

    /// Whole percent read, or nil before the book was opened.
    var percentRead: Int? {
        guard let share = progress?.percentage else { return nil }
        return Int((share * 100).rounded())
    }

    /// The short line under a book on a shelf.
    var shelfDetail: String {
        var parts: [String] = []
        if let percent = percentRead, percent > 0 { parts.append("\(percent)%") }
        switch audioState {
        case "ready":
            if let duration { parts.append(Self.formatLength(duration)) }
        case "pending":
            parts.append("Narrating")
        case "failed":
            parts.append("Ebook · narration failed")
        default:
            parts.append("Ebook")
        }
        return parts.joined(separator: " · ")
    }

    /// When the place was last set, if the gateway said.
    var updatedDate: Date? {
        guard let text = progress?.updatedAt else { return nil }
        return Self.gatewayDate.date(from: text)
    }

    /// "Read on Kobo at 8:05" today, "Read on Kobo on 12 Dec" before.
    func syncNote(now: Date = .now, calendar: Calendar = .current, locale: Locale = .current) -> String? {
        guard let date = updatedDate else { return nil }
        let device: String
        switch progress?.source {
        case "kobo": device = "Kobo"
        case "abs": device = "Audiobookshelf"
        case "phone": device = "iPhone"
        default: return nil
        }
        let verb = device == "Kobo" ? "Read" : "Heard"
        if calendar.isDate(date, inSameDayAs: now) {
            let time = date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: locale,
                                                       calendar: calendar, timeZone: calendar.timeZone))
            return "\(verb) on \(device) at \(time)"
        }
        let day = date.formatted(Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
            .day().month(.abbreviated))
        return "\(verb) on \(device) on \(day)"
    }

    /// "28 min", "15 h 10", "3 h".
    static func formatLength(_ seconds: Double) -> String {
        let minutes = Int((seconds / 60).rounded())
        if minutes < 60 { return "\(max(minutes, 1)) min" }
        let hours = minutes / 60
        let rest = minutes % 60
        return rest == 0 ? "\(hours) h" : String(format: "%d h %02d", hours, rest)
    }

    private static let gatewayDate: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f
    }()
}
