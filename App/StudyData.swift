import Foundation
import Observation

/// Một mục tải từ cổng khi mở xem. Kết quả chỉ giữ trong bộ nhớ.
@MainActor
@Observable
final class PortalLoader<Value: Sendable> {
    private(set) var value: Value?
    private(set) var error: Error?
    private(set) var isLoading = false
    @ObservationIgnored private var loadedAt: Date?
    private let work: @Sendable (PortalClient) async throws -> Value

    init(_ work: @escaping @Sendable (PortalClient) async throws -> Value) {
        self.work = work
    }

    func loadIfNeeded() async {
        if value != nil, let loadedAt, Date().timeIntervalSince(loadedAt) < 600 { return }
        await load()
    }

    /// Tải lại và hỏi lại cổng về quyền vào từng mục.
    func reload() async {
        await AppModel.shared.forgetAccess()
        await load()
    }

    private func load() async {
        // Chạy trong Task riêng để rời màn hình không làm hỏng lượt tải.
        await Task { await self.run() }.value
    }

    private func run() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            value = try await AppModel.shared.withPortal(work)
            error = nil
            loadedAt = Date()
        } catch {
            self.error = error
            switch error as? PortalError {
            case .blocked, .surveyRequired:
                // Trường vừa khoá mục này thì không hiện dữ liệu cũ nữa.
                value = nil
            default:
                break
            }
        }
    }
}

/// Các mục ngoài lịch của tài khoản đang đăng nhập.
@MainActor
final class StudyData {
    let grades = PortalLoader<GradeReport> { try await $0.fetchGrades() }
    let fees = PortalLoader<FeeOverview> { try await $0.fetchFees() }
    let programs = PortalLoader<[StudyProgram]> { try await $0.fetchPrograms() }
    let notices = PortalLoader<[NoticeGroup]> { try await $0.fetchNotices() }
    let menu = PortalLoader<[MenuEntry]> { try await $0.menu() }
}

/// Một trang của trường, mở trong ứng dụng với phiên đang đăng nhập.
struct PortalPage: Identifiable {
    var title: String
    /// Phần sau "#/" trong địa chỉ, hoặc địa chỉ đầy đủ nếu menu dẫn ra trang khác.
    var path: String
    var linkedURL = ""

    var id: String { "\(path)|\(linkedURL)" }

    var isExternal: Bool {
        let address = path.lowercased()
        return address.hasPrefix("https://") || address.hasPrefix("http://")
    }

    var url: URL? {
        URL(string: isExternal ? path : PortalClient.origin.absoluteString + "#/" + path)
    }

    static let home = PortalPage(title: "Cổng sinh viên", path: "home")
    static let survey = PortalPage(title: "Khảo sát đánh giá", path: "home/danhgia")
    static let payment = PortalPage(title: "Thanh toán học phí", path: "thanhtoanonline")
}

extension PortalPage {
    init(_ entry: MenuEntry) {
        self.init(title: entry.title, path: entry.url, linkedURL: entry.linkedURL)
    }
}
