import Foundation
import Security

enum Keychain {
    private struct Failure: LocalizedError {
        var errorDescription: String? { "Couldn’t access the login keychain. Unlock it and try again." }
    }

    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "com.sadrzadehsina.Tidyline",
         kSecAttrAccount as String: "OpenAI API key"]
    }

    static func read() throws -> String? {
        var query = self.query
        query[kSecReturnData as String] = true
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = item as? Data else { throw Failure() }
        return String(decoding: data, as: UTF8.self)
    }

    static func save(_ key: String) throws {
        let attributes = [kSecValueData as String: Data(key.utf8)]
        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            let newItem = query.merging(attributes) { _, new in new }
            guard SecItemAdd(newItem as CFDictionary, nil) == errSecSuccess else { throw Failure() }
        } else if status != errSecSuccess { throw Failure() }
    }

    static func remove() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw Failure() }
    }
}
