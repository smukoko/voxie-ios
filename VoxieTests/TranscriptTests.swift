import XCTest
@testable import Voxie

final class TranscriptTests: XCTestCase {
    /// Two documents, deflated: a faux small-caps heading, and a paragraph with
    /// spans, entities, a <br> and a comment before it.
    private let epub = Data(base64Encoded: """
        UEsDBBQAAAAAAKiRml1vYassFAAAABQAAAAIAAAAbWltZXR5cGVhcHBsaWNhdGlvbi9lcHViK3ppcFBLAwQUAAAACACokZpd4hXG\
        8lMAAABsAAAAFgAAAE1FVEEtSU5GL2NvbnRhaW5lci54bWyzsa/IzVEoSy0qzszPs1Uy1DNQsrezSc7PK0nMzEstsrMpys8vScvM\
        SS1GMBXSSnNydAsSSzJslfxdnQKC9UHqU/NK9PIL0pT07Wz0kTTpI8wCAFBLAwQUAAAACACokZpdQM6/kV8AAACqAAAAEQAAAE9F\
        QlBTL2NvbnRlbnQub3BmVc7RDYAgDEXRVQgD0AXAXaoWJQoSaSLjS1QC/jbnvlRHnDZcaNAeg7OUeNCOyQs3G4lSrCdZI5kywxFI\
        5ZX9LqEz488oBXwdjUFbTdEFesPiS/tUWMe62/iUn4f64A1QSwMEFAAAAAgAqJGaXTKl13Q/AAAAUwAAABQAAABPRUJQUy90ZXh0\
        L29uZS54aHRtbLPJKMnNsbPJSE1MsbMpySzJSbWrsNGHMGz0IcJJ+SmVQCWGdo4KfjbFBYl5dv4hrjb6YBZQjSGQgCjRBxsGAFBL\
        AwQUAAAACACokZpdPEreF6EAAADQAAAADwAAAE9FQlBTL3R3by54aHRtbCWPOw7CMBAFr7KAlC4xNDRZtkJ0iAIukMireIU/ie0E\
        5fbkU755zQya7CxhG/RMeChLwJ58QNUTlCWhlokW8pCYcrXSZWDqGw+ib8fvke6xKk6X67l+O8kG1foROM6AQs9YwStLQiVUON0k\
        UxuG1IjGNioqrB7GUHchaOCJvfiuKuLG4GPYQzY8Q2Mt/NhnGEbhbGcwwfHuojY9tcurreQPUEsBAhQDFAAAAAAAqJGaXW9hqywU\
        AAAAFAAAAAgAAAAAAAAAAAAAAIABAAAAAG1pbWV0eXBlUEsBAhQDFAAAAAgAqJGaXeIVxvJTAAAAbAAAABYAAAAAAAAAAAAAAIAB\
        OgAAAE1FVEEtSU5GL2NvbnRhaW5lci54bWxQSwECFAMUAAAACACokZpdQM6/kV8AAACqAAAAEQAAAAAAAAAAAAAAgAHBAAAAT0VC\
        UFMvY29udGVudC5vcGZQSwECFAMUAAAACACokZpdMqXXdD8AAABTAAAAFAAAAAAAAAAAAAAAgAFPAQAAT0VCUFMvdGV4dC9vbmUu\
        eGh0bWxQSwECFAMUAAAACACokZpdPEreF6EAAADQAAAADwAAAAAAAAAAAAAAgAHAAQAAT0VCUFMvdHdvLnhodG1sUEsFBgAAAAAF\
        AAUAOAEAAI4CAAAAAA==
        """)!

    private func map(_ json: String) throws -> NarrationMap {
        try JSONDecoder().decode(NarrationMap.self, from: Data(json.utf8))
    }

    func testJoinsTheBookAndItsTimes() throws {
        let transcript = try Transcript(epub: epub, map: map("""
            {"nodes": [
              {"xpath": "/body/DocFragment[1]/body/h1", "start": 0, "end": 1, "words": [[0,1,0,0.4],[2,6,0.5,1]]},
              {"xpath": "/body/DocFragment[2]/body/div/p[2]", "start": 2, "end": 9, "words": []},
              {"xpath": "/body/DocFragment[9]/body/p", "start": 10, "end": 11, "words": []}
            ]}
            """))
        XCTAssertEqual(transcript.lines.map(\.text), [
            "A NOTE", "Dr. Smith met Mr. Otis—he said “good evening.”", "Then they all went quietly home.",
        ])
        XCTAssertEqual(transcript.lines.map(\.isHeading), [true, false, false])
        XCTAssertEqual(transcript.lines.map(\.opensParagraph), [true, true, false])
        XCTAssertEqual(transcript.lines[0].words[1].start, 0.5)
        XCTAssertEqual(transcript.lines[1].start, 2)
        XCTAssertLessThan(transcript.lines[2].words.last!.start, 9)
    }

    func testFindsTheLineAndTheWord() {
        let line = { (id: Int, starts: [Double]) in
            Transcript.Line(id: id, words: starts.map { .init(text: "w", start: $0) }, end: starts.last! + 1,
                            isHeading: false, opensParagraph: true)
        }
        let transcript = Transcript(lines: [line(0, [1, 2]), line(1, [4, 5]), line(2, [10])])
        XCTAssertNil(transcript.lineIndex(at: 0.5))
        XCTAssertEqual(transcript.lineIndex(at: 3), 0)
        XCTAssertEqual(transcript.lineIndex(at: 99), 2)
        XCTAssertEqual(Transcript.wordIndex(in: transcript.lines[1], at: 4.9), 0)
        XCTAssertEqual(transcript.lines(from: 4, to: 10).map(\.id), [1])
        XCTAssertEqual(transcript.lines(from: 0, to: .infinity).count, 3)
        XCTAssertTrue(transcript.lines(from: 20, to: 30).isEmpty)
        XCTAssertTrue(Transcript(lines: []).lines(from: 0, to: 10).isEmpty)
    }

    func testPairsSpokenFormsWithThePage() {
        // Narrated "It was twenty three degrees outside", shown "It was 23 degrees outside".
        XCTAssertEqual(Transcript.pair(narrated: [2, 3, 6, 5, 7, 7], shown: [2, 3, 2, 7, 7]).map { $0 ?? -1 }.suffix(2),
                       [4, 5])
        XCTAssertEqual(Transcript.pair(narrated: [3, 4], shown: [3, 4]), [0, 1])
        XCTAssertEqual(Transcript.pair(narrated: [], shown: [3, 4]), [nil, nil])
        XCTAssertEqual(Transcript.pair(narrated: [3, 4], shown: []), [])
    }

    func testBreaksLongTextAndKeepsTitlesTogether() {
        let words = { (text: String) in Transcript.words(of: text) }
        XCTAssertEqual(Transcript.breaks(words("Mr. Otis was a man. He never lied to anyone.")), [0..<5, 5..<10])
        XCTAssertEqual(Transcript.breaks(words("Oh. No! It cannot be true. Ah.")), [0..<7])
        XCTAssertEqual(Transcript.breaks(words("When Mr. Hiram B. Otis bought it.")), [0..<7])
        let long = Transcript.breaks(Array(repeating: "word", count: 100))
        XCTAssertEqual(long.map(\.count), [45, 45, 10])
    }

    func testDamagedFilesAreRefused() {
        XCTAssertThrowsError(try Zip(Data("not a zip".utf8)))
        XCTAssertThrowsError(try Zip(epub.prefix(epub.count / 2)))
        XCTAssertThrowsError(try Zip(epub).read("nothing"))
    }

    func testANewNarrationIsANewCacheEntry() {
        let book = { (duration: Double) in
            AppBook(libId: "LBR-1", title: nil, author: nil, audioState: "ready", duration: duration, chapters: [],
                    progress: nil, cover: "", tracks: nil)
        }
        XCTAssertNotEqual(TranscriptStore.key(for: book(100)), TranscriptStore.key(for: book(101)))
    }

    /// A real book, when one is given: VOXIE_EPUB and VOXIE_TIMINGS are file paths.
    func testARealBook() throws {
        let env = ProcessInfo.processInfo.environment
        guard let epub = env["VOXIE_EPUB"], let timings = env["VOXIE_TIMINGS"] else { throw XCTSkip("no book given") }
        let map = try JSONDecoder().decode(NarrationMap.self, from: Data(contentsOf: URL(filePath: timings)))
        let started = Date()
        let transcript = try Transcript(epub: Data(contentsOf: URL(filePath: epub)), map: map)
        let words = transcript.lines.reduce(0) { $0 + $1.words.count }
        print("REAL BOOK: \(transcript.lines.count) lines, \(words) words, \(map.nodes.count) nodes, "
              + "longest line \(transcript.lines.map(\.words.count).max() ?? 0), \(Date().timeIntervalSince(started)) s")
        for line in transcript.lines.prefix(400).suffix(4) { print("REAL LINE:", line.start, line.text) }
        XCTAssertGreaterThan(words, map.nodes.reduce(0) { $0 + $1.words.count } * 9 / 10)
    }
}
