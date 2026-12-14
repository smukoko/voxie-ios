import Foundation
import Observation
import Security
import UIKit

/// The account and the books from the gateway. Signed out, the app shows sample data.
@MainActor
@Observable
final class LibraryStore {
    enum State {
        case signedOut
        case loading
        case loaded([AppBook])
        case failed(String)
    }

    private(set) var state: State = .signedOut
    private(set) var account: VoxieAccount?
    private(set) var covers: [String: UIImage] = [:]

    init() {
        account = AccountStore.load()
        if account != nil { state = .loading }
    }

    func refresh() async {
        guard let account else {
            state = .signedOut
            return
        }
        if case .loaded = state {} else { state = .loading }
        let client = VoxieClient(account: account)
        do {
            let books = try await client.books()
            state = .loaded(books)
            for book in books where covers[book.libId] == nil {
                if let image = await client.cover(of: book) { covers[book.libId] = image }
            }
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    func signIn(server: String, username: String, password: String) async throws {
        guard let url = VoxieClient.serverURL(from: server) else { throw VoxieError.badAddress }
        let candidate = VoxieAccount(server: url,
                                     username: username.trimmingCharacters(in: .whitespaces),
                                     key: VoxieClient.key(forPassword: password))
        try await VoxieClient(account: candidate).checkLogin()
        AccountStore.save(candidate)
        account = candidate
        covers = [:]
        state = .loading
        await refresh()
    }

    func signOut() {
        AccountStore.clear()
        account = nil
        covers = [:]
        state = .signedOut
    }
}

/// Server and name in UserDefaults, the key in the Keychain.
enum AccountStore {
    private static let serverKey = "voxie.server"
    private static let userKey = "voxie.username"
    private static let service = "voxie.gateway"

    static func load() -> VoxieAccount? {
        let defaults = UserDefaults.standard
        guard let text = defaults.string(forKey: serverKey), let url = URL(string: text),
              let user = defaults.string(forKey: userKey), let key = readKey(for: user) else { return nil }
        return VoxieAccount(server: url, username: user, key: key)
    }

    static func save(_ account: VoxieAccount) {
        clear()
        UserDefaults.standard.set(account.server.absoluteString, forKey: serverKey)
        UserDefaults.standard.set(account.username, forKey: userKey)
        let item: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account.username,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock,
            kSecValueData as String: Data(account.key.utf8),
        ]
        SecItemAdd(item as CFDictionary, nil)
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: serverKey)
        UserDefaults.standard.removeObject(forKey: userKey)
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: service]
        SecItemDelete(query as CFDictionary)
    }

    private static func readKey(for user: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: user,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
