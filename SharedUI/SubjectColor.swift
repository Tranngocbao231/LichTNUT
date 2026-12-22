import SwiftUI

extension Color {
    private static let subjectPalette: [Color] = [.blue, .orange, .green, .purple, .pink, .teal, .indigo, .brown]

    /// Mỗi môn giữ một màu cố định. Không dùng hashValue vì nó đổi sau mỗi lần mở ứng dụng.
    static func subject(_ name: String) -> Color {
        let sum = name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFFFF }
        return subjectPalette[sum % subjectPalette.count]
    }
}
