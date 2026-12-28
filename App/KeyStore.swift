import Foundation
import Security

/// Schlüssel der Anbieter im macOS-Schlüsselbund.
enum KeyStore {
    enum Key: String {
        case tmdb = "TMDB-Token"
        case omdb = "OMDb-Schlüssel"
    }

    private static let service = "RDE-rename"

    static func read(_ key: Key) -> String? {
        guard !AppInfo.isUITest else { return nil }
        var query = item(key)
        query[kSecReturnData] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Ein leerer Wert löscht den Eintrag.
    static func save(_ value: String, for key: Key) -> Bool {
        guard !AppInfo.isUITest else { return true }
        if value.isEmpty {
            let status = SecItemDelete(item(key) as CFDictionary)
            return status == errSecSuccess || status == errSecItemNotFound
        }
        let data = [kSecValueData: Data(value.utf8)] as CFDictionary
        let status = SecItemUpdate(item(key) as CFDictionary, data)
        guard status == errSecItemNotFound else { return status == errSecSuccess }
        var new = item(key)
        new[kSecValueData] = Data(value.utf8)
        return SecItemAdd(new as CFDictionary, nil) == errSecSuccess
    }

    private static func item(_ key: Key) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: key.rawValue]
    }
}
