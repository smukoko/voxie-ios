import Foundation
import UIKit

/// Sample content shown until the app talks to the Voxie server.
/// Titles and covers are real books (covers from Open Library); progress,
/// times and pages are made up and the screens label them as sample.
struct BookRef: Identifiable, Hashable {
    let id: String
    let title: String
    let author: String
    /// File name of the cover in the app bundle, without extension.
    let cover: String
}

struct CurrentBook {
    let book: BookRef
    let chapter: String
    let timeLeft: String
    let page: Int
    let koboNote: String
}

struct UpNextItem: Identifiable {
    enum State {
        case listening(progress: Double)
        case narrating(progress: Double)
        case ready
    }

    let book: BookRef
    let detail: String
    let state: State

    var id: String { book.id }
}

enum Sample {
    static let walden = BookRef(id: "walden", title: "Walden", author: "Henry David Thoreau", cover: "walden")
    static let worst = BookRef(id: "worst", title: "The Worst Journey in the World", author: "Apsley Cherry-Garrard", cover: "worst")
    static let pyramid = BookRef(id: "pyramid", title: "Inverting the Pyramid", author: "Jonathan Wilson", cover: "pyramid")
    static let pep = BookRef(id: "pep", title: "Pep Confidential", author: "Martí Perarnau", cover: "pep")
    static let vales = BookRef(id: "vales", title: "Fútbol: del análisis del juego", author: "Á. Vales Vázquez", cover: "vales")
    static let carling = BookRef(id: "carling", title: "Handbook of Soccer Match Analysis", author: "Carling, Williams, Reilly", cover: "carling")
    static let memmert = BookRef(id: "memmert", title: "Data Analytics in Football", author: "Memmert and Raabe", cover: "memmert")

    static let current = CurrentBook(
        book: walden,
        chapter: "Sounds",
        timeLeft: "28 min left",
        page: 112,
        koboNote: "Read on Kobo at 8:05 · same word here"
    )

    static let upNext: [UpNextItem] = [
        UpNextItem(book: walden, detail: "Sounds · 28 min left", state: .listening(progress: 0.34)),
        UpNextItem(book: worst, detail: "Narrating · ready about 21:40", state: .narrating(progress: 0.62)),
        UpNextItem(book: pyramid, detail: "Ready · 15 h 10", state: .ready),
    ]

    static let radar: [BookRef] = [vales, pep, carling, memmert]
}

/// The sample content in the shapes the Home screen draws.
extension Sample {
    static var hero: HeroModel {
        HeroModel(title: current.book.title,
                  subtitle: "\(current.book.author) · \(current.chapter) · \(current.timeLeft)",
                  image: Covers.image(current.book.cover),
                  canListen: true,
                  readLabel: "Read p. \(current.page)",
                  note: current.koboNote)
    }

    /// The hero's book for the player: no tracks, so the player says there is nothing to play.
    static var audioBook: AppBook {
        AppBook(libId: "sample-\(current.book.id)", title: current.book.title, author: current.book.author,
                audioState: "ready", duration: 4 * 3600,
                chapters: [AppBook.Chapter(title: current.chapter, start: 0, end: 4 * 3600)],
                progress: nil, cover: "", tracks: nil)
    }

    /// The opening of Walden's "Sounds" (public domain), at an even reading pace.
    static var transcript: Transcript {
        let paragraph = """
            But while we are confined to books, though the most select and classic, and read only particular \
            written languages, which are themselves but dialects and provincial, we are in danger of forgetting \
            the language which all things and events speak without metaphor, which alone is copious and standard. \
            Much is published, but little printed. The rays which stream through the shutter will be no longer \
            remembered when the shutter is wholly removed. No method nor discipline can supersede the necessity \
            of being forever on the alert.
            """
        let words = Transcript.words(of: paragraph).enumerated().map {
            Transcript.Word(text: $1, start: Double($0) * 0.4)
        }
        let lines = Transcript.breaks(words.map(\.text)).enumerated().map { n, range in
            Transcript.Line(id: n, words: Array(words[range]), end: Double(range.upperBound) * 0.4,
                            isHeading: false, opensParagraph: n == 0)
        }
        return Transcript(lines: lines)
    }

    static let transcriptTime = 5.0

    static var cards: [ShelfCard] {
        upNext.map { item in
            var progress: Double?
            var narrating: Double?
            switch item.state {
            case .listening(let share): progress = share
            case .narrating(let share): narrating = share
            case .ready: break
            }
            return ShelfCard(id: item.id, title: item.book.title, detail: item.detail,
                             image: Covers.image(item.book.cover), progress: progress,
                             narrating: narrating != nil, narratingShare: narrating)
        }
    }

    static var radarPosters: [(label: String, image: UIImage?)] {
        radar.map { (label: "\($0.title), \($0.author)", image: Covers.image($0.cover)) }
    }
}
