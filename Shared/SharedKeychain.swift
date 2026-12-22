import Foundation
import Security

/// Đường dự phòng để widget đọc lịch khi bản cài không có App Group.
/// Chỉ chứa lịch, không chứa mật khẩu hay token.
enum SharedKeychain {
    private static func query(group: String?) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "vn.lichtnut.snapshot",
            kSecAttrAccount as String: "lich",
        ]
        if let group { query[kSecAttrAccessGroup as String] = group }
        return query
    }

    static func save(_ data: Data) {
        guard let packed = try? (data as NSData).compressed(using: .lzfse) as Data else { return }
        clear()
        let saved = SignedEntitlements.current.keychainGroups.filter { add(packed, group: $0) }
        if saved.isEmpty { _ = add(packed, group: nil) }
    }

    private static func add(_ data: Data, group: String?) -> Bool {
        var item = query(group: group)
        item[kSecValueData as String] = data
        // Widget cần đọc được khi máy đang khoá.
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    static func loadAll() -> [Data] {
        var groups: [String?] = SignedEntitlements.current.keychainGroups
        groups.append(nil)
        return groups.compactMap { group in
            var item = query(group: group)
            item[kSecReturnData as String] = true
            item[kSecMatchLimit as String] = kSecMatchLimitOne
            var result: CFTypeRef?
            guard SecItemCopyMatching(item as CFDictionary, &result) == errSecSuccess,
                  let packed = result as? Data else { return nil }
            return try? (packed as NSData).decompressed(using: .lzfse) as Data
        }
    }

    /// Không nêu nhóm thì iOS xoá ở mọi nhóm mà tiến trình này được phép dùng.
    static func clear() {
        SecItemDelete(query(group: nil) as CFDictionary)
    }
}
