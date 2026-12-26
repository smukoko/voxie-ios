import CryptoKit
import Foundation
import UIKit

/// The owner's login on their Voxie gateway: the same account the Kobo uses.
struct VoxieAccount: Equatable {
    var server: URL
    var username: String
    /// What KOReader sends as x-auth-key: the password's MD5 (its protocol, not ours).
    var key: String
}

enum VoxieError: LocalizedError {
    case badAddress
    case badLogin
    case server(Int)

    var errorDescription: String? {
        switch self {
        case .badAddress: return "That server address does not look right."
        case .badLogin: return "The name or password is not right."
        case .server(let code): return "The server answered with an error (\(code))."
        }
    }
}

struct VoxieClient {
    let account: VoxieAccount
    var session: URLSession = .shared

    static func key(forPassword password: String) -> String {
        Insecure.MD5.hash(data: Data(password.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// "voxie.example.com" -> https://voxie.example.com; keeps an explicit http:// or port.
    /// A bare IP address ("49.13.0.1:3000") gets http://: a gateway without a domain has no
    /// certificate, and https:// there only times out.
    static func serverURL(from text: String) -> URL? {
        var trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmed.hasSuffix("/") { trimmed.removeLast() }
        guard !trimmed.isEmpty, !trimmed.contains(" ") else { return nil }
        let isIPv4 = trimmed.range(of: #"^\d{1,3}(\.\d{1,3}){3}(:\d+)?(/|$)"#, options: .regularExpression) != nil
        let withScheme = trimmed.contains("://") ? trimmed : "\(isIPv4 ? "http" : "https")://\(trimmed)"
        guard let url = URL(string: withScheme), let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http", url.host?.isEmpty == false else { return nil }
        return url
    }

    func request(_ path: String) -> URLRequest {
        let clean = path.hasPrefix("/") ? String(path.dropFirst()) : path
        var request = URLRequest(url: account.server.appending(path: clean))
        request.setValue(account.username, forHTTPHeaderField: "x-auth-user")
        request.setValue(account.key, forHTTPHeaderField: "x-auth-key")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 20
        return request
    }

    func data(_ path: String) async throws -> Data {
        let (data, response) = try await session.data(for: request(path))
        guard let http = response as? HTTPURLResponse else { throw VoxieError.server(0) }
        if http.statusCode == 401 { throw VoxieError.badLogin }
        guard (200..<300).contains(http.statusCode) else { throw VoxieError.server(http.statusCode) }
        return data
    }

    func checkLogin() async throws {
        _ = try await data("users/auth")
    }

    func books() async throws -> [AppBook] {
        try JSONDecoder().decode(BookList.self, from: try await data("app/books")).books
    }

    /// The book's cover, or nil when its EPUB has none.
    func cover(of book: AppBook) async -> UIImage? {
        guard let data = try? await data(book.cover) else { return nil }
        return UIImage(data: data)
    }
}
