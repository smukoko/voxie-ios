import Foundation
import Observation

/// The open book's transcript: fetched once, kept on the phone, joined off the main thread.
@MainActor
@Observable
final class TranscriptStore {
    enum State: Equatable {
        case none
        case loading
        case ready(Transcript)
        /// Why there is no text, in plain words.
        case failed(String)
    }

    private(set) var state: State = .none
    @ObservationIgnored private var bookKey: String?
    @ObservationIgnored private var task: Task<Void, Never>?

    func show(_ transcript: Transcript?) {
        task?.cancel()
        bookKey = nil
        state = transcript.map { .ready($0) } ?? .none
    }

    func load(_ book: AppBook, client: VoxieClient) {
        let key = Self.key(for: book)
        if bookKey == key {
            // Loaded or on its way; a failure is worth another try.
            if case .failed = state {} else { return }
        }
        task?.cancel()
        bookKey = key
        state = .loading
        task = Task {
            let result = await Self.fetch(book, key: key, client: client)
            guard !Task.isCancelled, bookKey == key else { return }
            state = result
        }
    }

    /// A book narrated again keeps its id but not its length, and must not show the old times.
    nonisolated static func key(for book: AppBook) -> String {
        let id = book.libId.filter { $0.isLetter || $0.isNumber || $0 == "-" }
        return "\(id)-\(Int(((book.duration ?? 0) * 1000).rounded()))-\(book.chapters.count)"
    }

    nonisolated private static func fetch(_ book: AppBook, key: String, client: VoxieClient) async -> State {
        if let kept = Cache.read(key), let transcript = try? join(kept), !transcript.lines.isEmpty {
            return .ready(transcript)
        }
        do {
            let parts = try await client.transcriptParts(of: book)
            let transcript = try join(parts)
            guard !transcript.lines.isEmpty else { return .failed("This book has no transcript.") }
            Cache.write(parts, key: key, libId: book.libId)
            return .ready(transcript)
        } catch VoxieError.server(404) {
            return .failed("This book has no transcript.")
        } catch is DecodingError {
            return .failed("The transcript could not be read.")
        } catch is Zip.Failure {
            return .failed("The transcript could not be read.")
        } catch {
            return .failed("The transcript did not load. Check that the phone can reach your server.")
        }
    }

    nonisolated private static func join(_ parts: (epub: Data, timings: Data)) throws -> Transcript {
        try Transcript(epub: parts.epub, map: JSONDecoder().decode(NarrationMap.self, from: parts.timings))
    }

    /// In Caches: iOS may clear it, and then it is fetched again.
    private enum Cache {
        static var folder: URL { URL.cachesDirectory.appending(path: "transcripts") }

        static func read(_ key: String) -> (epub: Data, timings: Data)? {
            guard let epub = try? Data(contentsOf: folder.appending(path: "\(key).epub")),
                  let timings = try? Data(contentsOf: folder.appending(path: "\(key).json")) else { return nil }
            return (epub, timings)
        }

        static func write(_ parts: (epub: Data, timings: Data), key: String, libId: String) {
            let files = FileManager.default
            try? files.createDirectory(at: folder, withIntermediateDirectories: true)
            // An earlier narration of the same book.
            for old in (try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
            where old.lastPathComponent.hasPrefix("\(libId)-") {
                try? files.removeItem(at: old)
            }
            try? parts.epub.write(to: folder.appending(path: "\(key).epub"), options: .atomic)
            try? parts.timings.write(to: folder.appending(path: "\(key).json"), options: .atomic)
        }
    }
}
