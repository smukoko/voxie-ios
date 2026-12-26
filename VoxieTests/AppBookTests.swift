import XCTest
@testable import Voxie

/// The app reads exactly what libra-sync's GET /app/books answers
/// (the shape tools/test_app_books.py checks on the server side).
final class AppBookTests: XCTestCase {
    private let reply = """
    {"books": [
      {"lib_id": "LBR-B", "title": "Ebook Only", "author": "Someone", "audio_state": "none",
       "duration": null, "chapters": [],
       "progress": {"percentage": 0.1, "updated_at": "2026-12-13 21:00:00", "source": "kobo"},
       "cover": "/app/books/LBR-B/cover"},
      {"lib_id": "LBR-A", "title": "Audio Book", "author": "Someone", "audio_state": "ready",
       "duration": 200.0,
       "chapters": [{"title": "One", "start": 0.0, "end": 100.0}, {"title": "Two", "start": 100.0, "end": 200.0}],
       "progress": {"percentage": 0.42, "updated_at": "2026-12-10 08:05:00", "source": "kobo"},
       "cover": "/app/books/LBR-A/cover",
       "tracks": [{"url": "/app/books/LBR-A/audio/1", "start": 0.0, "end": 100.0},
                  {"url": "/app/books/LBR-A/audio/2", "start": 100.0, "end": 200.0}]},
      {"lib_id": "LBR-C", "title": null, "author": null, "audio_state": "pending",
       "duration": null, "chapters": [], "progress": null, "cover": "/app/books/LBR-C/cover"}
    ]}
    """

    private func books() throws -> [AppBook] {
        try JSONDecoder().decode(BookList.self, from: Data(reply.utf8)).books
    }

    func testDecodesTheGatewayReply() throws {
        let list = try books()
        XCTAssertEqual(list.map(\.libId), ["LBR-B", "LBR-A", "LBR-C"])
        let audio = list[1]
        XCTAssertEqual(audio.duration, 200.0)
        XCTAssertEqual(audio.chapters.map(\.title), ["One", "Two"])
        XCTAssertEqual(audio.chapters[1].start, 100.0)
        XCTAssertEqual(audio.progress?.percentage, 0.42)
        XCTAssertEqual(audio.cover, "/app/books/LBR-A/cover")
        XCTAssertNil(list[2].progress)
    }

    func testShelfDetails() throws {
        let list = try books()
        XCTAssertEqual(list[0].shelfDetail, "10% · Ebook")
        XCTAssertEqual(list[1].shelfDetail, "42% · 3 min")
        XCTAssertEqual(list[2].shelfDetail, "Narrating")
        XCTAssertEqual(list[2].displayTitle, "Untitled")
        XCTAssertTrue(list[1].hasAudio)
        XCTAssertFalse(list[0].hasAudio)
        XCTAssertFalse(list[2].hasAudio)
    }

    func testTracksMakeABookPlayable() throws {
        let list = try books()
        XCTAssertEqual(list[1].tracks?.map(\.url), ["/app/books/LBR-A/audio/1", "/app/books/LBR-A/audio/2"])
        XCTAssertTrue(list[1].canPlay)
        // A gateway from before the player routes sends no tracks.
        XCTAssertNil(list[0].tracks)
        XCTAssertFalse(list[0].canPlay)
    }

    func testHeardOnThePhone() throws {
        let json = """
        {"lib_id": "LBR-P", "title": "T", "author": null, "audio_state": "ready", "duration": 10,
         "chapters": [], "progress": {"percentage": 0.5, "updated_at": "2026-12-10 08:05:00", "source": "phone"},
         "cover": "/c"}
        """
        let book = try JSONDecoder().decode(AppBook.self, from: Data(json.utf8))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let later = ISO8601DateFormatter().date(from: "2026-12-14T09:00:00Z")!
        let note = try XCTUnwrap(book.syncNote(now: later, calendar: calendar, locale: Locale(identifier: "en_GB")))
        XCTAssertTrue(note.hasPrefix("Heard on iPhone on 10"), note)
    }

    func testLengths() {
        XCTAssertEqual(AppBook.formatLength(28 * 60), "28 min")
        XCTAssertEqual(AppBook.formatLength(10), "1 min")
        XCTAssertEqual(AppBook.formatLength(3 * 3600), "3 h")
        XCTAssertEqual(AppBook.formatLength(15 * 3600 + 10 * 60), "15 h 10")
        XCTAssertEqual(AppBook.formatLength(12 * 3600 + 5 * 60), "12 h 05")
    }

    func testSyncNote() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let locale = Locale(identifier: "en_GB")
        let audio = try books()[1]   // read on the Kobo 2026-12-10 08:05 UTC
        let sameDay = ISO8601DateFormatter().date(from: "2026-12-10T20:00:00Z")!
        let later = ISO8601DateFormatter().date(from: "2026-12-14T09:00:00Z")!
        // The locale decides the hour's leading zero (en_GB gives "8:05" on iOS 18.5).
        let today = try XCTUnwrap(audio.syncNote(now: sameDay, calendar: calendar, locale: locale))
        XCTAssertNotNil(today.range(of: #"^Read on Kobo at 0?8:05$"#, options: .regularExpression), today)
        let note = try XCTUnwrap(audio.syncNote(now: later, calendar: calendar, locale: locale))
        XCTAssertTrue(note.hasPrefix("Read on Kobo on 10"), note)
        XCTAssertNil(try books()[2].syncNote(now: later, calendar: calendar, locale: locale))
    }

    func testLoginKeyIsKOReadersMD5() {
        XCTAssertEqual(VoxieClient.key(forPassword: "pw"), "8fe4c11451281c094a6578e6ddbf5eed")
        XCTAssertEqual(VoxieClient.key(forPassword: "café"), "07117fe4a1ebd544965dc19573183da2")
    }

    func testServerAddresses() {
        XCTAssertEqual(VoxieClient.serverURL(from: "voxie.example.com")?.absoluteString, "https://voxie.example.com")
        XCTAssertEqual(VoxieClient.serverURL(from: " http://1.2.3.4:3000/ ")?.absoluteString, "http://1.2.3.4:3000")
        XCTAssertEqual(VoxieClient.serverURL(from: "1.2.3.4:3000")?.absoluteString, "http://1.2.3.4:3000")
        XCTAssertEqual(VoxieClient.serverURL(from: "1.2.3.4.example.com")?.absoluteString, "https://1.2.3.4.example.com")
        XCTAssertNil(VoxieClient.serverURL(from: ""))
        XCTAssertNil(VoxieClient.serverURL(from: "ftp://x"))
        XCTAssertNil(VoxieClient.serverURL(from: "not an address"))
    }

    func testRequestsCarryTheKoboLogin() {
        let account = VoxieAccount(server: URL(string: "http://1.2.3.4:3000")!, username: "reader", key: "abc")
        let request = VoxieClient(account: account).request("/app/books/LBR-A/cover")
        XCTAssertEqual(request.url?.absoluteString, "http://1.2.3.4:3000/app/books/LBR-A/cover")
        XCTAssertEqual(request.value(forHTTPHeaderField: "x-auth-user"), "reader")
        XCTAssertEqual(request.value(forHTTPHeaderField: "x-auth-key"), "abc")
    }
}
