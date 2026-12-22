import Foundation

/// Nơi ứng dụng ghi lịch và widget đọc lịch. Không chứa mật khẩu hay token.
/// Ghi vào mọi nơi dùng chung được, khi đọc thì lấy bản mới nhất.
enum SnapshotStore {
    static let baseGroup = "group.vn.lichtnut.app"

    static let groupDirectories: [URL] = {
        // AltStore ghi tên nhóm mới vào Info.plist; các công cụ khác chỉ đổi trong chữ ký.
        let renamed = Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String] ?? []
        let names: Set<String> = Set(SignedEntitlements.current.appGroups).union(renamed).union([baseGroup])
        var own: [URL] = []
        var others: [URL] = []
        for name in names.sorted() {
            guard let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: name) else { continue }
            if name.contains(baseGroup) { own.append(url) } else { others.append(url) }
        }
        // Ưu tiên nhóm của ứng dụng này, tránh ghi vào nhóm của công cụ cài.
        return own.isEmpty ? others : own
    }()

    private static func file(in directory: URL) -> URL { directory.appending(path: "lich.json") }

    static func load() -> Snapshot? {
        let files = (groupDirectories + [URL.applicationSupportDirectory]).compactMap { try? Data(contentsOf: file(in: $0)) }
        return (files + SharedKeychain.loadAll())
            .compactMap { try? JSONDecoder().decode(Snapshot.self, from: $0) }
            .max { $0.updatedAt < $1.updatedAt }
    }

    /// Chỉ lưu trong vùng riêng của tiến trình đang chạy.
    static func savePrivately(_ snapshot: Snapshot) throws {
        try write(try JSONEncoder().encode(snapshot), in: URL.applicationSupportDirectory)
    }

    static func save(_ snapshot: Snapshot) throws {
        let data = try JSONEncoder().encode(snapshot)
        try write(data, in: URL.applicationSupportDirectory)
        for directory in groupDirectories { try write(data, in: directory) }
        SharedKeychain.save(data)
    }

    private static func write(_ data: Data, in directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = file(in: directory)
        try data.write(to: url, options: .atomic)
        #if os(iOS)
        // Widget cần đọc được khi máy đang khoá.
        try FileManager.default.setAttributes(
            [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: url.path)
        #endif
    }

    static func clear() {
        for directory in groupDirectories + [URL.applicationSupportDirectory] {
            try? FileManager.default.removeItem(at: file(in: directory))
        }
        SharedKeychain.clear()
    }
}
