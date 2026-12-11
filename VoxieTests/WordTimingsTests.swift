import XCTest
@testable import Voxie

final class WordTimingsTests: XCTestCase {
    private let timings = WordTimings(starts: [1.0, 1.4, 2.0, 2.0, 3.5])

    func testBeforeFirstWordIsNil() {
        XCTAssertNil(timings.wordIndex(at: 0.5))
    }

    func testExactStartPicksThatWord() {
        XCTAssertEqual(timings.wordIndex(at: 1.4), 1)
    }

    func testBetweenWordsPicksEarlierWord() {
        XCTAssertEqual(timings.wordIndex(at: 1.7), 1)
    }

    func testSameStartPicksLastOfThem() {
        XCTAssertEqual(timings.wordIndex(at: 2.0), 3)
    }

    func testAfterLastWordPicksLastWord() {
        XCTAssertEqual(timings.wordIndex(at: 99), 4)
    }

    func testEmptyIsNil() {
        XCTAssertNil(WordTimings(starts: []).wordIndex(at: 1))
    }
}
