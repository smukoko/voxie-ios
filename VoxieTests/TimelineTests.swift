import XCTest
@testable import Voxie

/// The player's arithmetic: a book's seconds across its chapter files.
final class TimelineTests: XCTestCase {
    private let timeline = Timeline(
        tracks: [AppBook.Track(url: "/1", start: 0, end: 100),
                 AppBook.Track(url: "/2", start: 100, end: 250),
                 AppBook.Track(url: "/3", start: 250, end: 300)],
        chapters: [AppBook.Chapter(title: "One", start: 0, end: 100),
                   AppBook.Chapter(title: "Two", start: 100, end: 250),
                   AppBook.Chapter(title: "Three", start: 250, end: 300)])

    func testLocatesTheFileAndTheOffsetInIt() {
        XCTAssertEqual(timeline.locate(0).index, 0)
        XCTAssertEqual(timeline.locate(99.5).index, 0)
        XCTAssertEqual(timeline.locate(100).index, 1)
        XCTAssertEqual(timeline.locate(130).offset, 30, accuracy: 0.001)
        XCTAssertEqual(timeline.locate(260).index, 2)
        XCTAssertEqual(timeline.locate(260).offset, 10, accuracy: 0.001)
    }

    func testClampsOutsideTheBook() {
        XCTAssertEqual(timeline.locate(-5).index, 0)
        XCTAssertEqual(timeline.locate(-5).offset, 0)
        XCTAssertEqual(timeline.locate(999).index, 2)
        XCTAssertEqual(timeline.locate(999).offset, 50, accuracy: 0.001)
        XCTAssertEqual(timeline.duration, 300)
    }

    func testChapters() {
        XCTAssertEqual(timeline.chapter(at: 0)?.title, "One")
        XCTAssertEqual(timeline.chapter(at: 150)?.title, "Two")
        XCTAssertEqual(timeline.chapter(at: 300)?.title, "Three")
        XCTAssertEqual(timeline.nextChapterStart(from: 150), 250)
        XCTAssertNil(timeline.nextChapterStart(from: 260))
    }

    func testPreviousChapterGoesToTheStartFirst() {
        XCTAssertEqual(timeline.previousChapterStart(from: 150), 100)   // well into Two: its start
        XCTAssertEqual(timeline.previousChapterStart(from: 101), 0)     // just past Two's start: One
        XCTAssertEqual(timeline.previousChapterStart(from: 1), 0)       // the first chapter stays
    }

    func testNoTracks() {
        let empty = Timeline(tracks: [], chapters: [])
        XCTAssertEqual(empty.duration, 0)
        XCTAssertEqual(empty.locate(10).index, 0)
        XCTAssertNil(empty.chapter(at: 10))
    }

    func testClockTimes() {
        XCTAssertEqual(clockTime(65), "1:05")
        XCTAssertEqual(clockTime(3729), "1:02:09")
        XCTAssertEqual(clockTime(-3), "0:00")
    }
}
