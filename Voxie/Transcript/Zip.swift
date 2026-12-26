import Foundation

/// Reads files out of a ZIP (an EPUB is one). Just what EPUBs use: stored and
/// deflated entries, no encryption, no ZIP64.
struct Zip {
    enum Failure: Error { case notAZip, missing(String), unsupported(String), damaged(String) }

    /// No text file in a book comes near this; a file claiming more is refused.
    static let largestEntry = 64 * 1024 * 1024

    private struct Entry {
        let method: Int, compressed: Int, size: Int, header: Int
    }

    private let bytes: Data
    private var entries: [String: Entry] = [:]

    init(_ data: Data) throws {
        bytes = Data(data)
        // The directory's own record sits at the end, before a comment of at most 64 KB.
        guard bytes.count >= 22 else { throw Failure.notAZip }
        var end = bytes.count - 22
        let floor = max(0, end - 65_535)
        while end >= floor, u32(end) != 0x0605_4b50 { end -= 1 }
        guard end >= floor else { throw Failure.notAZip }
        var at = u32(end + 16)
        for _ in 0..<u16(end + 10) {
            guard at + 46 <= bytes.count, u32(at) == 0x0201_4b50 else { throw Failure.notAZip }
            let nameLength = u16(at + 28)
            guard at + 46 + nameLength <= bytes.count else { throw Failure.notAZip }
            let name = String(decoding: bytes[(at + 46)..<(at + 46 + nameLength)], as: UTF8.self)
            entries[name] = Entry(method: u16(at + 10), compressed: u32(at + 20), size: u32(at + 24),
                                  header: u32(at + 42))
            at += 46 + nameLength + u16(at + 30) + u16(at + 32)
        }
    }

    func read(_ name: String) throws -> Data {
        guard let entry = entries[name] ?? name.removingPercentEncoding.flatMap({ entries[$0] }) else {
            throw Failure.missing(name)
        }
        guard entry.size <= Self.largestEntry else { throw Failure.unsupported(name) }
        guard entry.header + 30 <= bytes.count, u32(entry.header) == 0x0403_4b50 else { throw Failure.damaged(name) }
        let start = entry.header + 30 + u16(entry.header + 26) + u16(entry.header + 28)
        guard start + entry.compressed <= bytes.count else { throw Failure.damaged(name) }
        let raw = bytes.subdata(in: start..<(start + entry.compressed))
        switch entry.method {
        case 0:
            return raw
        case 8:
            if entry.size == 0 { return Data() }
            // Apple's "zlib" is raw DEFLATE, which is what a ZIP holds.
            guard let out = try? (raw as NSData).decompressed(using: .zlib) as Data else {
                throw Failure.damaged(name)
            }
            return out
        default:
            throw Failure.unsupported(name)
        }
    }

    private func u16(_ at: Int) -> Int {
        guard at >= 0, at + 2 <= bytes.count else { return 0 }
        return Int(bytes[at]) | Int(bytes[at + 1]) << 8
    }

    private func u32(_ at: Int) -> Int { u16(at) | u16(at + 2) << 16 }
}
