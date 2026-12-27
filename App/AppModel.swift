import BackgroundTasks
import Foundation
import Observation
import UIKit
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
    /// Lần gần nhất widget xác nhận đã nhận lịch.
    private(set) var widgetReceivedAt: Date? = UserDefaults.standard.object(forKey: "widgetReceivedAt") as? Date
    var errorMessage: String?
    /// Lịch của các học kỳ khác, tải khi xem tháng hoặc năm xa hôm nay.
    private(set) var archive = SemesterArchive()
    private(set) var loadingYears: Set<Int> = []
    private(set) var failedYears: Set<Int> = []
    /// Điểm, học phí… đã tải trong lần mở này. Không ghi xuống máy.
    private(set) var study = StudyData()

    /// Cả ứng dụng dùng chung một kết nối, để việc gia hạn phiên không giẫm lên nhau.
    @ObservationIgnored private var client: PortalClient?
    private let server = SnapshotServer(key: SnapshotLink.key()) {
        Task { @MainActor in AppModel.shared.widgetDidReceive() }
    }
    @ObservationIgnored private var servingTask: Task<Void, Never>?
    @ObservationIgnored private var backgroundToken = UIBackgroundTaskIdentifier.invalid

    var isSignedIn: Bool { session != nil }

    private init() {
        // Keychain còn sau khi gỡ ứng dụng, nên lần mở đầu tiên phải xoá dữ liệu của lần cài trước.
        if !UserDefaults.standard.bool(forKey: "hasLaunched") {
            Keychain.delete(.session)
            Keychain.delete(.credentials)
            SnapshotStore.clear()
            UserDefaults.standard.set(true, forKey: "hasLaunched")
        }
        #if DEBUG
        if Demo.isOn {
            session = Demo.session
            snapshot = Demo.snapshot
            return
        }
        #endif
        session = Keychain.load(PortalSession.self, for: .session)
        snapshot = session == nil ? nil : SnapshotStore.load()
        if session != nil { archive = SemesterArchive.load() }
        if let session {
            client = PortalClient(session: session, credentials: Keychain.load(Credentials.self, for: .credentials))
        }
        if let snapshot {
            // Sau khi cập nhật ứng dụng, chép lịch sẵn có sang chỗ widget đọc mà không chờ tải lại.
            try? SnapshotStore.save(Self.forWidgets(snapshot))
            server.publish(Self.forWidgets(snapshot))
        } else if UserDefaults.standard.bool(forKey: "signedOut") {
            // Chỉ bảo widget xoá lịch khi người dùng đã chủ động đăng xuất.
            server.publish(nil)
        }
        server.start()
    }

    // MARK: Chuyển lịch sang widget

    /// Gửi kèm nền đang chọn trong ứng dụng.
    private static func forWidgets(_ snapshot: Snapshot) -> Snapshot {
        var copy = snapshot
        copy.theme = Theme.choice
        return copy
    }

    private func pushToWidgets() {
        if let snapshot { server.publish(Self.forWidgets(snapshot)) }
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func widgetDidReceive() {
        widgetReceivedAt = Date()
        UserDefaults.standard.set(widgetReceivedAt, forKey: "widgetReceivedAt")
    }

    func didBecomeActive() async {
        servingTask?.cancel()
        endBackgroundTask()
        if let snapshot { server.publish(Self.forWidgets(snapshot)) }
        server.start { WidgetCenter.shared.reloadAllTimelines() }
        await refreshIfStale()
        // Quyền thông báo có thể vừa được đổi trong Cài đặt.
        await Reminders.shared.update(for: snapshot)
    }

    /// Thức thêm ít giây sau khi về màn hình chính, để widget kịp lấy lịch.
    func didEnterBackground() {
        scheduleBackgroundRefresh()
        endBackgroundTask()
        backgroundToken = UIApplication.shared.beginBackgroundTask { [weak self] in
            self?.server.stop()
            self?.endBackgroundTask()
        }
        pushToWidgets()
        servingTask?.cancel()
        servingTask = Task {
            try? await Task.sleep(for: .seconds(20))
            guard !Task.isCancelled else { return }
            server.stop()
            endBackgroundTask()
        }
    }

    private func endBackgroundTask() {
        guard backgroundToken != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundToken)
        backgroundToken = .invalid
    }

    func refreshInBackground() async {
        scheduleBackgroundRefresh()
        server.start()
        await refresh()
        // Chờ widget lấy lịch mới trước khi iOS tạm dừng ứng dụng.
        try? await Task.sleep(for: .seconds(8))
        if UIApplication.shared.applicationState == .background { server.stop() }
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
        await finishSignIn(fresh, credentials: remember ? credentials : nil)
    }

    /// Nhận phiên từ trang web của trường. Ném lỗi nếu phiên chưa dùng được, ví dụ còn chờ OTP.
    func adopt(_ candidate: PortalSession) async throws {
        let client = PortalClient(session: candidate)
        try await client.verify()
        Keychain.delete(.credentials)
        await finishSignIn(await client.session ?? candidate, credentials: nil)
    }

    private func finishSignIn(_ fresh: PortalSession, credentials: Credentials?) async {
        if let old = session, old.displayName != fresh.displayName
            || (!old.username.isEmpty && !fresh.username.isEmpty && old.username != fresh.username) {
            // Đổi sang tài khoản khác thì không giữ lịch của người trước.
            snapshot = nil
            SnapshotStore.clear()
            archive = SemesterArchive()
            SemesterArchive.clear()
        }
        loadingYears = []
        failedYears = []
        client = PortalClient(session: fresh, credentials: credentials)
        study = StudyData()
        store(fresh)
        needsLogin = false
        errorMessage = nil
        // Lượt tải của phiên cũ, nếu còn, sẽ tự bỏ kết quả.
        isRefreshing = false
        // Chạy riêng, vì màn hình đăng nhập đóng lại giữa chừng sẽ huỷ việc đang chờ của nó.
        await Task { await refresh() }.value
    }

    func signOut() {
        client = nil
        isRefreshing = false
        session = nil
        snapshot = nil
        study = StudyData()
        needsLogin = false
        errorMessage = nil
        archive = SemesterArchive()
        loadingYears = []
        failedYears = []
        Keychain.delete(.session)
        Keychain.delete(.credentials)
        SnapshotStore.clear()
        SemesterArchive.clear()
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.refreshTaskID)
        UserDefaults.standard.set(true, forKey: "signedOut")
        server.publish(nil)
        WidgetCenter.shared.reloadAllTimelines()
        Task { await Reminders.shared.update(for: nil) }
    }

    private func store(_ fresh: PortalSession) {
        session = fresh
        Keychain.save(fresh, for: .session)
        UserDefaults.standard.set(false, forKey: "signedOut")
    }

    // MARK: Gọi cổng sinh viên

    /// Chạy một việc với cổng, rồi lưu token mới nếu cổng vừa đổi.
    func withPortal<Value: Sendable>(_ work: @Sendable (PortalClient) async throws -> Value) async throws -> Value {
        guard let client else { throw PortalError.sessionExpired }
        do {
            let value = try await work(client)
            await saveRenewedSession(of: client)
            return value
        } catch {
            // Token có thể đã được đổi mới, kể cả khi bước sau bị lỗi.
            await saveRenewedSession(of: client)
            if self.client === client { noteFailure(error) }
            throw error
        }
    }

    private func saveRenewedSession(of client: PortalClient) async {
        let latest = await client.session
        // Người dùng có thể đã đăng xuất hoặc đổi tài khoản trong lúc chờ.
        guard self.client === client, let latest, latest != session else { return }
        store(latest)
    }

    private func noteFailure(_ error: Error) {
        switch error as? PortalError {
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

    /// Quên quyền vào từng mục đã hỏi trước đó, để hỏi lại cổng.
    func forgetAccess() async {
        await client?.clearAccessCache()
    }

    /// Trang của trường mở trong ứng dụng vừa tự gia hạn phiên.
    func adoptFromPage(_ json: JSONObject) async {
        guard let client, let fresh = PortalSession(json: json, previous: session) else { return }
        await client.adopt(fresh)
        await saveRenewedSession(of: client)
    }

    // MARK: Cập nhật lịch

    func refresh() async {
        guard !isRefreshing, let client else { return }
        isRefreshing = true
        defer { if self.client === client { isRefreshing = false } }

        let previous = snapshot
        do {
            let fresh = try await withPortal { try await $0.fetchSnapshot(previous: previous) }
            // Đã đăng xuất trong lúc tải thì bỏ kết quả.
            guard self.client === client else { return }
            snapshot = fresh
            if fresh.semesters != previous?.semesters || fresh.examSemesters != previous?.examSemesters {
                // Vừa sang học kỳ khác: học kỳ cũ không còn được tải thường xuyên, nên xem lại năm thì tải lại.
                archive.years = [:]
            }
            needsLogin = false
            // Có mạng lại rồi thì thử tải tiếp các năm đang thiếu.
            failedYears = []
            errorMessage = fresh.warning
            do {
                try SnapshotStore.save(Self.forWidgets(fresh))
            } catch {
                errorMessage = "Không lưu được lịch cho widget. \(error.localizedDescription)"
            }
            pushToWidgets()
            await Reminders.shared.update(for: fresh)
        } catch {
            guard self.client === client, !(error is CancellationError) else { return }
            errorMessage = error.localizedDescription
        }
    }

    /// Tải các học kỳ trong năm này mà lịch gần đây chưa có. Mỗi năm một ngày tải nhiều nhất một lần.
    func loadYear(_ year: Int, again: Bool = false) async {
        guard let client, snapshot != nil, !needsLogin, !loadingYears.contains(year) else { return }
        if !again {
            if failedYears.contains(year) { return }
            if let loaded = archive.years[year], Date().timeIntervalSince(loaded) < 86_400 { return }
        }
        failedYears.remove(year)
        loadingYears.insert(year)
        defer { if self.client === client { loadingYears.remove(year) } }
        do {
            let fresh = try await withPortal { try await $0.fetchYear(year) }
            guard self.client === client else { return }
            archive.merge(fresh)
            archive.save()
        } catch {
            guard self.client === client else { return }
            failedYears.insert(year)
        }
    }

    func reloadWidgets() {
        if let snapshot {
            do {
                try SnapshotStore.save(Self.forWidgets(snapshot))
            } catch {
                errorMessage = "Không lưu được lịch cho widget. \(error.localizedDescription)"
            }
        }
        if let snapshot { server.publish(Self.forWidgets(snapshot)) }
        server.start { WidgetCenter.shared.reloadAllTimelines() }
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
