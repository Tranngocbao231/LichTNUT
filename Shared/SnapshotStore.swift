import Foundation

/// Nơi ứng dụng ghi lịch và widget đọc lịch. Không chứa mật khẩu hay token.
enum SnapshotStore {
    static let baseGroup = "group.vn.lichtnut.app"

    /// Sideloadly/AltStore đổi tên App Group khi ký lại, nên phải đọc tên thật từ hồ sơ ký.
    static let sharedDirectory: URL? = {
        let candidates = signedGroups() + [baseGroup]
        for group in candidates {
            if let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) { return url }
        }
        return nil
    }()

    static var isShared: Bool { sharedDirectory != nil }

    private static var fileURL: URL {
        (sharedDirectory ?? URL.applicationSupportDirectory).appending(path: "lich.json")
    }

    static func load() -> Snapshot? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        return try? JSONDecoder().decode(Snapshot.self, from: data)
    }

    static func save(_ snapshot: Snapshot) throws {
        let url = fileURL
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        // Widget cần đọc được khi máy đang khoá.
        try JSONEncoder().encode(snapshot).write(to: url, options: .atomic)
        #if os(iOS)
        try FileManager.default.setAttributes(
            [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: url.path)
        #endif
    }

    static func clear() {
        try? FileManager.default.removeItem(at: fileURL)
    }

    private static func signedGroups() -> [String] {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url) else { return [] }
        return groups(inProvisioningProfile: data)
    }

    static func groups(inProvisioningProfile data: Data) -> [String] {
        guard let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex),
              let plist = try? PropertyListSerialization.propertyList(
                from: data.subdata(in: start.lowerBound..<end.upperBound), format: nil) as? [String: Any],
              let entitlements = plist["Entitlements"] as? [String: Any],
              let groups = entitlements["com.apple.security.application-groups"] as? [String] else { return [] }
        // Ứng dụng và widget phải chọn cùng một nhóm, nên thứ tự phải cố định.
        return groups.sorted { a, b in
            let (x, y) = (a.contains(baseGroup), b.contains(baseGroup))
            return x == y ? a < b : x
        }
    }
}
