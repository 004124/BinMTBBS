import Foundation
import Security

// MARK: - Keychain

enum KeychainStore {
    private static let service = "cc.binmt.bbs.session"

    static func save(_ data: Data, account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
        var attributes = query
        attributes[kSecValueData as String] = data
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(attributes as CFDictionary, nil)
    }

    static func load(account: String) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess else { return nil }
        return result as? Data
    }

    static func delete(account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}

// MARK: - Cookie persistence

final class SessionManager {
    static let shared = SessionManager()

    static let baseURL = URL(string: "https://bbs.binmt.cc/")!
    static let host = "bbs.binmt.cc"
    private let storage = HTTPCookieStorage.shared
    private let keychainAccount = "forum-cookies-v1"
    private let defaults = UserDefaults.standard

    private init() {
        restoreCookies()
    }

    func cookies(for url: URL = SessionManager.baseURL) -> [HTTPCookie] {
        storage.cookies(for: url) ?? []
    }

    func hasAuthCookie() -> Bool {
        cookies().contains { cookie in
            let name = cookie.name.lowercased()
            return name.hasSuffix("_auth") && !cookie.value.isEmpty && cookie.value != "deleted"
        }
    }

    func setCookie(name: String, value: String, domain: String = SessionManager.host, path: String = "/", expires: Date? = nil, secure: Bool = true) {
        var properties: [HTTPCookiePropertyKey: Any] = [
            .name: name,
            .value: value,
            .domain: domain,
            .path: path,
            .secure: secure ? "TRUE" : "FALSE"
        ]
        if let expires = expires { properties[.expires] = expires }
        if let cookie = HTTPCookie(properties: properties) {
            storage.setCookie(cookie)
        }
    }

    func deleteCookie(named name: String) {
        for cookie in cookies() where cookie.name == name {
            storage.deleteCookie(cookie)
        }
    }

    func clearForumCookies() {
        guard let all = storage.cookies else { return }
        for cookie in all {
            let domain = cookie.domain.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
            if domain.hasSuffix("binmt.cc") {
                storage.deleteCookie(cookie)
            }
        }
    }

    func clearAll() {
        clearForumCookies()
        KeychainStore.delete(account: keychainAccount)
        defaults.removeObject(forKey: "mtbbs.currentUid")
        defaults.removeObject(forKey: "mtbbs.username")
    }

    func persistCookies() {
        let list = cookies() + (storage.cookies(for: URL(string: "https://cdn.binmt.cc/")!) ?? [])
        var seen = Set<String>()
        let encoded: [[String: Any]] = list.compactMap { cookie in
            let key = cookie.domain + "|" + cookie.name + "|" + cookie.path
            guard seen.insert(key).inserted else { return nil }
            var item: [String: Any] = [
                "name": cookie.name,
                "value": cookie.value,
                "domain": cookie.domain,
                "path": cookie.path,
                "secure": cookie.isSecure
            ]
            if let expires = cookie.expiresDate { item["expires"] = expires.timeIntervalSince1970 }
            return item
        }
        guard let data = try? JSONSerialization.data(withJSONObject: encoded) else { return }
        KeychainStore.save(data, account: keychainAccount)
    }

    func restoreCookies() {
        guard let data = KeychainStore.load(account: keychainAccount),
              let list = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return }
        let now = Date()
        for item in list {
            guard let name = item["name"] as? String, let value = item["value"] as? String,
                  let domain = item["domain"] as? String, let path = item["path"] as? String else { continue }
            if let expires = item["expires"] as? TimeInterval, Date(timeIntervalSince1970: expires) < now { continue }
            var properties: [HTTPCookiePropertyKey: Any] = [
                .name: name, .value: value, .domain: domain, .path: path,
                .secure: (item["secure"] as? Bool ?? true) ? "TRUE" : "FALSE"
            ]
            if let expires = item["expires"] as? TimeInterval { properties[.expires] = Date(timeIntervalSince1970: expires) }
            if let cookie = HTTPCookie(properties: properties) {
                storage.setCookie(cookie)
            }
        }
    }

    /// 导入浏览器复制出来的整段 Cookie（name=value; name2=value2）。
    @discardableResult
    func importCookieHeader(_ raw: String) -> Int {
        clearForumCookies()
        var count = 0
        let cleaned = raw.replacingOccurrences(of: "Cookie:", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: "\n", with: ";")
            .replacingOccurrences(of: "\r", with: "")
        for part in cleaned.split(separator: ";") {
            let pieces = part.split(separator: "=", maxSplits: 1)
            guard pieces.count == 2 else { continue }
            let name = pieces[0].trimmingCharacters(in: .whitespacesAndNewlines)
            let value = pieces[1].trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { continue }
            setCookie(name: name, value: value, expires: Date().addingTimeInterval(60 * 60 * 24 * 30))
            count += 1
        }
        persistCookies()
        return count
    }
}
