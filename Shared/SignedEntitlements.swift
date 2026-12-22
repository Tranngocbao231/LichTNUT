import Foundation

/// Quyền thật sự nằm trong chữ ký của bản đang cài.
/// Sideloadly/AltStore có thể đổi tên hoặc bỏ bớt quyền khi ký lại, nên không thể tin tên viết sẵn trong mã.
struct SignedEntitlements: Equatable, Sendable {
    var appGroups: [String] = []
    var keychainGroups: [String] = []

    static let current = Bundle.main.executableURL.flatMap { read($0) } ?? SignedEntitlements()

    static func read(_ executable: URL) -> SignedEntitlements? {
        guard let data = try? Data(contentsOf: executable, options: .mappedIfSafe) else { return nil }
        return parse(data)
    }

    /// Chữ ký nằm cuối file chạy: 4 byte 0xFADE7171, 4 byte độ dài (big-endian), rồi tới plist.
    static func parse(_ data: Data) -> SignedEntitlements? {
        let magic = Data([0xFA, 0xDE, 0x71, 0x71])
        var searchEnd = data.endIndex
        while let hit = data.range(of: magic, options: .backwards, in: data.startIndex..<searchEnd) {
            searchEnd = hit.lowerBound
            let header = data[hit.upperBound...].prefix(4)
            guard header.count == 4 else { continue }
            let length = header.reduce(0) { ($0 << 8) | Int($1) }
            guard length > 8, length <= data.endIndex - hit.lowerBound else { continue }
            let body = data.subdata(in: (hit.upperBound + 4)..<(hit.lowerBound + length))
            guard let object = try? PropertyListSerialization.propertyList(from: body, format: nil),
                  let plist = object as? [String: Any] else { continue }
            return SignedEntitlements(
                appGroups: plist["com.apple.security.application-groups"] as? [String] ?? [],
                keychainGroups: plist["keychain-access-groups"] as? [String] ?? [])
        }
        return nil
    }
}
