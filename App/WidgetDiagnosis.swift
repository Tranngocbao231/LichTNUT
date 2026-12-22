import Foundation

/// Xem bản đang cài có widget không và được cấp quyền gì.
struct WidgetDiagnosis {
    let hasWidget: Bool
    /// Dòng kỹ thuật để chụp gửi khi cần sửa lỗi.
    let details: String

    static func run() -> WidgetDiagnosis {
        let app = SignedEntitlements.current
        let widgetURL = Bundle.main.builtInPlugInsURL?.appending(path: "LichTNUTWidget.appex/LichTNUTWidget")
        guard let widgetURL, FileManager.default.fileExists(atPath: widgetURL.path) else {
            return WidgetDiagnosis(hasWidget: false, details: "Không có LichTNUTWidget.appex")
        }
        let widget = SignedEntitlements.read(widgetURL) ?? SignedEntitlements()
        func list(_ names: [String]) -> String { names.isEmpty ? "không có" : names.joined(separator: ", ") }
        return WidgetDiagnosis(hasWidget: true, details: """
            App Group của app: \(list(app.appGroups))
            App Group của widget: \(list(widget.appGroups))
            Keychain của app: \(list(app.keychainGroups))
            Keychain của widget: \(list(widget.keychainGroups))
            Kết nối nội bộ: \(SnapshotLink.key() == nil ? "không có khoá" : "sẵn sàng")
            """)
    }
}
