import BackgroundTasks
import Foundation
import Observation
import WidgetKit

@MainActor
@Observable
final class AppModel {
    static let shared = AppModel()
    nonisolated static let refreshTaskID = "vn.lichtnut.app.refresh"

    private(set) var session: PortalSession?
    private(set) var snapshot: Snapshot?
    private(set) var isRefreshing = false
    /// true khi phiên hết hạn và không tự đăng nhập lại được; lịch đã lưu vẫn xem được.
    private(set) var needsLogin = false
    var errorMessage: String?

    var isSignedIn: Bool { session != nil }

    private init() {
        // Keychain còn sau khi gỡ ứng dụng, nên lần mở đầu tiên phải xoá dữ liệu của lần cài trước.
        if !UserDefaults.standard.bool(forKey: "hasLaunched") {
            Keychain.delete(.session)
            Keychain.delete(.credentials)
            UserDefaults.standard.set(true, forKey: "hasLaunched")
        }
        session = Keychain.load(PortalSession.self, for: .session)
        snapshot = session == nil ? nil : SnapshotStore.load()
    }

    // MARK: Đăng nhập

    func signIn(username: String, password: String, remember: Bool) async throws {
        let credentials = Credentials(username: username, password: password)
        let client = PortalClient(credentials: credentials)
        try await client.login()
        try await client.verify()
        guard let fresh = await client.session else { throw PortalError.sessionExpired }
        if remember {
            Keychain.save(credentials, for: .credentials)
        } else {
            Keychain.delete(.credentials)
        }
        await finishSignIn(fresh)
    }

    /// Nhận phiên từ trang web của trường. Ném lỗi nếu phiên chưa dùng được, ví dụ còn chờ OTP.
    func adopt(_ candidate: PortalSession) async throws {
        let client = PortalClient(session: candidate)
        try await client.verify()
        Keychain.delete(.credentials)
        await finishSignIn(await client.session ?? candidate)
    }

    private func finishSignIn(_ fresh: PortalSession) async {
        if let old = session, old.displayName != fresh.displayName {
            // Đổi sang tài khoản khác thì không giữ lịch của người trước.
            snapshot = nil
            SnapshotStore.clear()
        }
        store(fresh)
        needsLogin = false
        errorMessage = nil
        await refresh()
    }

    func signOut() {
        session = nil
        snapshot = nil
        needsLogin = false
        errorMessage = nil
        Keychain.delete(.session)
        Keychain.delete(.credentials)
        SnapshotStore.clear()
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.refreshTaskID)
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func store(_ fresh: PortalSession) {
        session = fresh
        Keychain.save(fresh, for: .session)
    }

    // MARK: Cập nhật lịch

    func refresh() async {
        guard !isRefreshing, let current = session else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        let client = PortalClient(session: current, credentials: Keychain.load(Credentials.self, for: .credentials))
        var failure: Error?
        var fresh: Snapshot?
        do {
            fresh = try await client.fetchSnapshot(previous: snapshot)
        } catch {
            failure = error
        }

        // Người dùng có thể đã đăng xuất trong lúc tải: khi đó bỏ kết quả.
        let latest = await client.session
        guard session == current else { return }
        // Token có thể đã được đổi mới, kể cả khi bước sau bị lỗi.
        if let latest, latest != current { store(latest) }

        if let fresh {
            snapshot = fresh
            needsLogin = false
            errorMessage = fresh.warning
            do {
                try SnapshotStore.save(fresh)
            } catch {
                errorMessage = "Không lưu được lịch cho widget. \(error.localizedDescription)"
            }
            WidgetCenter.shared.reloadAllTimelines()
        } else if let failure, !(failure is CancellationError) {
            errorMessage = failure.localizedDescription
            switch failure as? PortalError {
            case .invalidCredentials:
                // Không thử lại mật khẩu sai trong nền, tránh bị khoá tài khoản.
                Keychain.delete(.credentials)
                needsLogin = true
            case .sessionExpired, .otpRequired, .mustChangePassword:
                needsLogin = true
            default:
                break
            }
        }
    }

    func refreshIfStale() async {
        if let updated = snapshot?.updatedAt, Date().timeIntervalSince(updated) < 3600 { return }
        await refresh()
    }

    func scheduleBackgroundRefresh() {
        guard isSignedIn else { return }
        let request = BGAppRefreshTaskRequest(identifier: Self.refreshTaskID)
        request.earliestBeginDate = Date().addingTimeInterval(6 * 3600)
        // iOS từ chối khi người dùng tắt cập nhật ngầm; lịch vẫn cập nhật khi mở ứng dụng.
        try? BGTaskScheduler.shared.submit(request)
    }
}
