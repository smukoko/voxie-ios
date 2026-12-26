import Foundation

/// GET /app/books/<id>/timings: where the narrator is, paragraph by paragraph and
/// word by word. Positions only; the text comes from the book's own EPUB.
struct NarrationMap: Decodable {
    struct Node: Decodable {
        let xpath: String
        let start: Double?
        let end: Double?
        /// [char_start, char_end, start, end] per narrated word.
        let words: [[Double?]]
    }

    let nodes: [Node]
}

/// The book as it is read out: lines of words, each with its second in the book.
struct Transcript: Equatable {
    struct Word: Equatable {
        let text: String
        let start: Double
    }

    struct Line: Equatable, Identifiable {
        let id: Int
        let words: [Word]
        let end: Double
        let isHeading: Bool
        /// The first line of its paragraph: more room above it.
        let opensParagraph: Bool

        var start: Double { words[0].start }
        var text: String { words.map(\.text).joined(separator: " ") }
    }

    let lines: [Line]

    /// The line heard at `time`; nil before the first.
    func lineIndex(at time: Double) -> Int? {
        Self.lastIndex(count: lines.count, at: time) { lines[$0].start }
    }

    /// The word heard at `time` in a line; nil before its first.
    static func wordIndex(in line: Line, at time: Double) -> Int? {
        lastIndex(count: line.words.count, at: time) { line.words[$0].start }
    }

    /// The lines that start in [start, end): one chapter's.
    func lines(from start: Double, to end: Double) -> ArraySlice<Line> {
        // A chapter's first word can carry a time a hair before the file's start.
        let first = (lineIndex(at: start - 0.05) ?? -1) + 1
        let last = lineIndex(at: end - 0.05) ?? -1
        return first <= last ? lines[first...last] : []
    }

    private static func lastIndex(count: Int, at time: Double, start: (Int) -> Double) -> Int? {
        var low = 0, high = count
        while low < high {
            let mid = (low + high) / 2
            if start(mid) <= time { low = mid + 1 } else { high = mid }
        }
        return low == 0 ? nil : low - 1
    }
}

// MARK: - Joining the book and its map

extension Transcript {
    init(epub: Data, map: NarrationMap) throws {
        let zip = try Zip(epub)
        let spine = try Self.spine(of: zip)
        var bodies: [Int: Markup] = [:]
        var lines: [Line] = []
        var latest = 0.0
        var at = 0
        while at < map.nodes.count {
            // A paragraph too long for one request comes as several nodes in a row.
            let path = map.nodes[at].xpath
            var nodes: [NarrationMap.Node] = []
            while at < map.nodes.count, map.nodes[at].xpath == path {
                nodes.append(map.nodes[at])
                at += 1
            }
            guard let (document, steps) = Self.split(path), spine.indices.contains(document - 1) else { continue }
            if bodies[document] == nil {
                // Read in order: one document at a time is enough.
                bodies = [document: Markup.parse(try zip.read(spine[document - 1])).first("body")
                    ?? Markup.parse(Data())]
            }
            guard let paragraph = bodies[document]?.resolve(steps) else { continue }
            let shown = Self.words(of: paragraph.text)
            guard !shown.isEmpty else { continue }

            var starts = Self.starts(of: shown, nodes: nodes)
            for i in starts.indices {
                latest = max(latest, starts[i])
                starts[i] = latest
            }
            let words = Swift.zip(shown, starts).map { Word(text: $0, start: $1) }
            let heading = paragraph.tag.count == 2 && paragraph.tag.hasPrefix("h")
            for (n, range) in Self.breaks(shown, whole: heading).enumerated() {
                let end = range.upperBound < words.count ? words[range.upperBound].start
                    : max(nodes.last?.end ?? 0, words[range.upperBound - 1].start)
                lines.append(Line(id: lines.count, words: Array(words[range]), end: end,
                                  isHeading: heading, opensParagraph: n == 0))
            }
        }
        self.lines = lines
    }

    /// The book's documents in reading order: KOReader's DocFragment[1...n].
    static func spine(of zip: Zip) throws -> [String] {
        let container = Markup.parse(try zip.read("META-INF/container.xml"))
        guard let opfPath = container.first("rootfile")?.attributes["full-path"] else {
            throw Zip.Failure.missing("rootfile")
        }
        let opf = Markup.parse(try zip.read(opfPath))
        var hrefs: [String: String] = [:]
        for item in opf.all("item") {
            if let id = item.attributes["id"], let href = item.attributes["href"] { hrefs[id] = href }
        }
        let folder = opfPath.split(separator: "/").dropLast()
        return opf.all("itemref").compactMap { $0.attributes["idref"].flatMap { hrefs[$0] } }.map { href in
            var parts = folder
            for part in href.split(separator: "/") where part != "." {
                if part == ".." { _ = parts.popLast() } else { parts.append(part) }
            }
            return parts.joined(separator: "/")
        }
    }

    /// "/body/DocFragment[3]/body/div/p[10]" -> (3, ["div", "p[10]"]).
    static func split(_ path: String) -> (document: Int, steps: [Substring])? {
        guard let match = path.wholeMatch(of: #/\/body\/DocFragment\[(\d+)\]\/body((?:\/[^\/]+)*)/#),
              let document = Int(match.1) else { return nil }
        return (document, match.2.split(separator: "/"))
    }

    static func words(of text: String) -> [String] {
        text.unicodeScalars.split { $0.properties.isWhitespace }.map { String($0) }
    }

    /// When each shown word is spoken.
    ///
    /// The narrator's text can differ from the page ("Dr." is read "Doctor"), and the
    /// map has only word lengths, so words are paired by their lengths in order.
    static func starts(of shown: [String], nodes: [NarrationMap.Node]) -> [Double] {
        var lengths: [Int] = [], times: [Double] = []
        for word in nodes.flatMap(\.words) where word.count >= 3 {
            guard let from = word[0], let to = word[1], let start = word[2] else { continue }
            lengths.append(Int(to - from))
            times.append(start)
        }
        let shownLengths = shown.map { $0.unicodeScalars.count }
        guard !times.isEmpty else {
            // A map without word times: spread the words over the paragraph's.
            let from = nodes.first?.start ?? 0
            let span = max(0, (nodes.last?.end ?? from) - from)
            let total = Double(max(1, shownLengths.reduce(0) { $0 + $1 + 1 }))
            var before = 0
            return shownLengths.map { length in
                defer { before += length + 1 }
                return from + span * Double(before) / total
            }
        }
        if lengths.count == shown.count { return times }
        var last = times[0]
        return pair(narrated: lengths, shown: shownLengths).map { index in
            if let index { last = times[index] }
            return last
        }
    }

    /// For each shown word the narrated one, or nil: the cheapest alignment of
    /// the two rows of lengths, near the diagonal.
    static func pair(narrated: [Int], shown: [Int]) -> [Int?] {
        let n = narrated.count, m = shown.count
        let band = abs(n - m) + 12, width = 2 * band + 1, gap = 3, far = Int.max / 4
        func low(_ i: Int) -> Int { i * m / max(n, 1) - band }
        // 0 pair, 1 skip a narrated word, 2 skip a shown one.
        var moves = [UInt8](repeating: 2, count: (n + 1) * width)
        var before = [Int](repeating: far, count: width)
        for k in 0..<width where low(0) + k >= 0 && low(0) + k <= m { before[k] = (low(0) + k) * gap }
        for i in stride(from: 1, through: n, by: 1) {
            var now = [Int](repeating: far, count: width)
            let shift = low(i) - low(i - 1)
            for k in 0..<width {
                let j = low(i) + k
                guard j >= 0, j <= m else { continue }
                var best = far, move: UInt8 = 1
                let up = k + shift
                if j > 0, before.indices.contains(up - 1) {
                    best = before[up - 1] + min(abs(narrated[i - 1] - shown[j - 1]), 5)
                    move = 0
                }
                if before.indices.contains(up), before[up] + gap < best { best = before[up] + gap; move = 1 }
                if k > 0, now[k - 1] + gap < best { best = now[k - 1] + gap; move = 2 }
                now[k] = min(best, far)
                moves[i * width + k] = move
            }
            before = now
        }
        var out = [Int?](repeating: nil, count: m)
        var i = n, j = m
        while j > 0 {
            let k = j - low(i)
            let move = i == 0 || !(0..<width).contains(k) ? 2 : moves[i * width + k]
            switch move {
            case 0: out[j - 1] = i - 1; i -= 1; j -= 1
            case 1: i -= 1
            default: j -= 1
            }
        }
        return out
    }

    /// Lines to show: sentences, short ones together, very long ones cut at a pause.
    static func breaks(_ words: [String], whole: Bool = false) -> [Range<Int>] {
        guard !whole else { return [0..<words.count] }
        var out: [Range<Int>] = []
        var start = 0
        for i in words.indices {
            let length = i + 1 - start
            let bare = words[i].reversed().drop { "\"'”’»)]*".contains($0) }
            let sentence = bare.first.map { ".!?…".contains($0) } ?? false
            let pause = bare.first.map { ",;:—–".contains($0) } ?? false
            // "Mr. Otis", "Hiram B. Otis": a full stop with a name behind it. "I." can end a sentence.
            let name = String(bare.reversed()).trimmingCharacters(in: .punctuationCharacters)
            let title = bare.first == "." && (titles.contains(name.lowercased())
                || (name.count == 1 && name != "I" && name.first!.isUppercase))
            if (sentence && !title && length >= 4) || (pause && length >= 28) || length >= 45 {
                out.append(start..<(i + 1))
                start = i + 1
            }
        }
        if start < words.count {
            // A leftover word or two belongs to the line before.
            if words.count - start < 3, let last = out.popLast() { start = last.lowerBound }
            out.append(start..<words.count)
        }
        return out
    }

    private static let titles: Set<String> = [
        "mr", "mrs", "ms", "dr", "st", "rev", "prof", "sr", "jr", "capt", "col", "gen", "lt", "sgt", "hon", "m", "mme",
    ]
}
