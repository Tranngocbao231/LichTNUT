import Foundation
import Security

/// Lưu token và mật khẩu trong Keychain, chỉ trên máy này, không đồng bộ iCloud.
enum Keychain {
    enum Key: String {
        case credentials, session
    }

    private static func query(_ key: Key) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "vn.lichtnut.app",
            kSecAttrAccount as String: key.rawValue,
        ]
    }

    @discardableResult
    static func save<T: Encodable>(_ value: T, for key: Key) -> Bool {
        guard let data = try? JSONEncoder().encode(value) else { return false }
        SecItemDelete(query(key) as CFDictionary)
        var item = query(key)
        item[kSecValueData as String] = data
        // Cần đọc được khi cập nhật ngầm lúc máy khoá.
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    static func load<T: Decodable>(_ type: T.Type, for key: Key) -> T? {
        var item = query(key)
        item[kSecReturnData as String] = true
        item[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(item as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    static func delete(_ key: Key) {
        SecItemDelete(query(key) as CFDictionary)
    }
}
