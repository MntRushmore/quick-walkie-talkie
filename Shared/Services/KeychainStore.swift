import Foundation
import Security

enum KeychainStore {
    private static let service = "com.rushilchopra.quickwalkietalkie"
    private static let account = "session-token"

    /// Available after the first unlock following a reboot, so background launches
    /// (push, Watch wake) can still read the saved session.
    private static let accessible = kSecAttrAccessibleAfterFirstUnlock

    private static var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    static func saveToken(_ token: String) {
        let data = Data(token.utf8)
        // Update in place when the item already exists so the session is never briefly missing.
        let update: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: accessible,
        ]
        let status = SecItemUpdate(baseQuery as CFDictionary, update as CFDictionary)
        if status == errSecSuccess { return }
        SecItemDelete(baseQuery as CFDictionary)
        var add = baseQuery
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = accessible
        SecItemAdd(add as CFDictionary, nil)
    }

    static func loadToken() -> String? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else { return nil }
        // Upgrade items saved by older builds (WhenUnlocked default) to AfterFirstUnlock.
        SecItemUpdate(baseQuery as CFDictionary, [kSecAttrAccessible as String: accessible] as CFDictionary)
        return String(data: data, encoding: .utf8)
    }

    static func clear() {
        SecItemDelete(baseQuery as CFDictionary)
    }
}
