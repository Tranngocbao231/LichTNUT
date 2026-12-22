import Observation
import QuickLook
import SwiftUI
import WebKit

/// Trình duyệt nhỏ cho các trang của trường. Đăng ký môn, đóng học phí… đều làm trên trang thật;
/// ứng dụng không đọc hay lưu thông tin thẻ, tài khoản ngân hàng.
@MainActor
@Observable
final class PortalBrowser: NSObject {
    /// Trang chính và các cửa sổ mà trang mở thêm; cửa sổ cuối đang hiện.
    private(set) var pages: [WKWebView] = []
    private(set) var isLoading = false
    private(set) var canGoBack = false
    private(set) var host = ""
    private(set) var failure: String?
    /// Tệp vừa tải về, ví dụ bảng điểm hoặc hoá đơn.
    var file: URL?

    @ObservationIgnored private var observers: [NSKeyValueObservation] = []
    /// Token trang web đang dùng, để biết bên nào vừa gia hạn.
    @ObservationIgnored private var pageToken = ""
    @ObservationIgnored private var files: [ObjectIdentifier: URL] = [:]
    private let folder = FileManager.default.temporaryDirectory.appending(path: "portal-\(UUID().uuidString)")

    // MARK: Mở và đóng

    func open(_ page: PortalPage) async {
        failure = nil
        pages = []
        isLoading = true
        let model = AppModel.shared
        do {
            let configuration = WKWebViewConfiguration()
            configuration.websiteDataStore = .nonPersistent()
            // Trang của trường mở phiếu in, hoá đơn sau khi tải xong dữ liệu chứ không ngay lúc bấm.
            configuration.preferences.javaScriptCanOpenWindowsAutomatically = true

            var address = page.url
            if !page.linkedURL.isEmpty {
                let link = page.linkedURL
                address = try await model.withPortal { await $0.ticketURL(for: link) }
            } else if !page.isExternal {
                let user = try await model.withPortal { try await $0.webUser() }
                pageToken = model.session?.accessToken ?? ""
                if let script = Self.signInScript(user) {
                    configuration.userContentController.addUserScript(
                        WKUserScript(source: script, injectionTime: .atDocumentStart, forMainFrameOnly: true))
                }
            }
            guard let address else { throw PortalError.noData }
            let webView = WKWebView(frame: .zero, configuration: configuration)
            add(webView)
            webView.load(URLRequest(url: address))
        } catch {
            isLoading = false
            failure = error.localizedDescription
        }
    }

    func close() {
        observers = []
        pages.forEach { $0.stopLoading() }
        pages = []
        try? FileManager.default.removeItem(at: folder)
    }

    /// Điều kiện chạy ngay trong trang: địa chỉ mà ứng dụng thấy có thể đã là của trang kế tiếp.
    private static let isPortal = "location.origin + '/' === '\(PortalClient.origin.absoluteString)'"

    /// Đặt phiên vào đúng chỗ trang web cất nó, và chỉ trên trang của trường.
    private static func signInScript(_ user: String) -> String? {
        guard let literal = quoted(user) else { return nil }
        return """
        if (\(isPortal) && !sessionStorage.getItem('CURRENT_USER')) {
          sessionStorage.setItem('otp', '0');
          sessionStorage.setItem('CURRENT_USER', \(literal));
        }
        """
    }

    /// Chuỗi JSON cũng là chuỗi hợp lệ trong JavaScript.
    private static func quoted(_ text: String) -> String? {
        (try? JSONEncoder().encode(text)).flatMap { String(data: $0, encoding: .utf8) }
    }

    // MARK: Giữ chung một phiên

    /// Trang web và ứng dụng đều có thể gia hạn phiên; bên nào có token mới thì đưa cho bên kia.
    func syncSession() async {
        guard let page = pages.first, page.url?.scheme == "https", page.url?.host() == PortalClient.origin.host() else { return }
        guard let text = try? await page.evaluateJavaScript(
            "\(Self.isPortal) ? sessionStorage.getItem('CURRENT_USER') : null") as? String,
              let json = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? JSONObject else { return }
        let model = AppModel.shared
        let token = json.text("access_token")
        if token != pageToken {
            pageToken = token
            await model.adoptFromPage(json)
        } else if let latest = model.session, latest.accessToken != token, latest.username == json.text("userName"),
                  let user = latest.userJSON, let literal = Self.quoted(user) {
            pageToken = latest.accessToken
            _ = try? await page.evaluateJavaScript(
                "if (\(Self.isPortal)) { sessionStorage.setItem('CURRENT_USER', \(literal)); } true")
        }
    }

    // MARK: Điều hướng

    func goBack() {
        guard let top = pages.last else { return }
        if top.canGoBack {
            top.goBack()
        } else if pages.count > 1 {
            remove(top)
        }
    }

    func reload() {
        pages.last?.reload()
    }

    /// Trang trong ứng dụng không tự in được khi trường gọi lệnh in, nên có nút riêng (in hoặc lưu PDF).
    func printPage() {
        guard let top = pages.last else { return }
        let controller = UIPrintInteractionController.shared
        let info = UIPrintInfo(dictionary: nil)
        info.outputType = .general
        info.jobName = top.title ?? "Cổng sinh viên"
        controller.printInfo = info
        controller.printFormatter = top.viewPrintFormatter()
        controller.present(animated: true, completionHandler: nil)
    }

    private func add(_ webView: WKWebView) {
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        pages.append(webView)
        watchTop()
    }

    private func remove(_ webView: WKWebView) {
        guard webView !== pages.first else { return }
        pages.removeAll { $0 === webView }
        watchTop()
    }

    private func watchTop() {
        observers = []
        guard let top = pages.last else { return }
        observers = [
            top.observe(\.canGoBack) { [weak self] _, _ in Task { @MainActor [weak self] in self?.readState() } },
            top.observe(\.isLoading) { [weak self] _, _ in Task { @MainActor [weak self] in self?.readState() } },
            top.observe(\.url) { [weak self] _, _ in Task { @MainActor [weak self] in self?.readState() } },
        ]
        readState()
    }

    private func readState() {
        guard let top = pages.last else { return }
        isLoading = top.isLoading
        canGoBack = top.canGoBack || pages.count > 1
        host = top.url?.host() ?? ""
    }

    // MARK: Hỏi người dùng

    private func ask(_ text: String, canCancel: Bool, from webView: WKWebView) async -> Bool {
        // Cửa sổ vừa mở có thể chưa kịp lên màn hình; khi đó hỏi từ trang chính.
        var top = (webView.window ?? pages.first?.window)?.rootViewController
        while let next = top?.presentedViewController, !next.isBeingDismissed { top = next }
        guard let presenter = top else { return false }
        while presenter.isBeingPresented { try? await Task.sleep(for: .milliseconds(100)) }
        guard presenter.viewIfLoaded?.window != nil else { return false }
        return await withCheckedContinuation { continuation in
            let alert = UIAlertController(title: webView.url?.host(), message: text, preferredStyle: .alert)
            if canCancel {
                alert.addAction(UIAlertAction(title: "Huỷ", style: .cancel) { _ in continuation.resume(returning: false) })
            }
            alert.addAction(UIAlertAction(title: "Đồng ý", style: .default) { _ in continuation.resume(returning: true) })
            presenter.present(alert, animated: true)
        }
    }
}

// MARK: - Phản hồi của WebKit

extension PortalBrowser: WKNavigationDelegate {
    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        failure = nil
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        // Phiên đã nằm trong trang. Bỏ đoạn mã đi để lần tải lại không đặt lại token cũ.
        if webView === pages.first { webView.configuration.userContentController.removeAllUserScripts() }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        let code = (error as NSError).code
        // 102: WebKit dừng vì chuyển sang tải tệp hoặc mở ngoài ứng dụng.
        guard code != NSURLErrorCancelled, code != 102 else { return }
        failure = "Không mở được trang. \(error.localizedDescription)"
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        webView.reload()
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
        if navigationAction.shouldPerformDownload { return .download }
        guard let url = navigationAction.request.url, let scheme = url.scheme?.lowercased() else { return .cancel }
        if ["https", "about", "blob", "data"].contains(scheme) { return .allow }
        // Trang không mã hoá, số điện thoại, ứng dụng ngân hàng…: hỏi trước rồi giao cho iOS.
        guard navigationAction.targetFrame?.isMainFrame != false else { return .cancel }
        if await ask("Mở liên kết này bên ngoài ứng dụng?\n\(url.host() ?? scheme)", canCancel: true, from: webView) {
            _ = await UIApplication.shared.open(url)
        }
        closeIfEmpty(webView)
        return .cancel
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        let response = navigationResponse.response as? HTTPURLResponse
        let disposition = response?.value(forHTTPHeaderField: "Content-Disposition")?.lowercased() ?? ""
        return navigationResponse.canShowMIMEType && !disposition.hasPrefix("attachment") ? .allow : .download
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        download.delegate = self
        closeIfEmpty(webView)
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        download.delegate = self
        closeIfEmpty(webView)
    }

    /// Cửa sổ chỉ mở ra để tải tệp thì đóng luôn.
    private func closeIfEmpty(_ webView: WKWebView) {
        if webView.backForwardList.currentItem == nil { remove(webView) }
    }
}

extension PortalBrowser: WKUIDelegate {
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        let popup = WKWebView(frame: .zero, configuration: configuration)
        add(popup)
        return popup
    }

    func webViewDidClose(_ webView: WKWebView) {
        remove(webView)
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo) async {
        _ = await ask(message, canCancel: false, from: webView)
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo) async -> Bool {
        await ask(message, canCancel: true, from: webView)
    }
}

extension PortalBrowser: WKDownloadDelegate {
    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String) async -> URL? {
        let name = (suggestedFilename as NSString).lastPathComponent
        // Mỗi tệp một thư mục, vì WebKit không ghi đè tệp trùng tên.
        let target = folder.appending(path: UUID().uuidString)
        try? FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        let url = target.appending(path: name.isEmpty ? "tai-lieu" : name)
        files[ObjectIdentifier(download)] = url
        return url
    }

    func downloadDidFinish(_ download: WKDownload) {
        file = files.removeValue(forKey: ObjectIdentifier(download))
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        files[ObjectIdentifier(download)] = nil
        guard let top = pages.last else { return }
        Task { _ = await ask("Không tải được tệp. \(error.localizedDescription)", canCancel: false, from: top) }
    }
}

// MARK: - Màn hình

struct PortalPageView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var browser = PortalBrowser()
    let page: PortalPage

    var body: some View {
        NavigationStack {
            ZStack {
                GlassBackdrop()
                ForEach(browser.pages, id: \.self) { webView in
                    WebViewContainer(webView: webView).ignoresSafeArea(.container, edges: .bottom)
                }
                if let failure = browser.failure {
                    VStack(spacing: 14) {
                        Text(failure).font(.subheadline).multilineTextAlignment(.center)
                        Button("Thử lại") { Task { await browser.open(page) } }
                            .buttonStyle(GlassButtonStyle(tint: .accentColor))
                    }
                    .glassCard(tint: .orange)
                    .padding(24)
                } else if browser.pages.isEmpty {
                    ProgressView("Đang mở trang của trường…")
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { pageToolbar }
        }
        .interactiveDismissDisabled()
        .quickLookPreview($browser.file)
        .task {
            await browser.open(page)
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3))
                await browser.syncSession()
            }
        }
    }

    @ToolbarContentBuilder
    private var pageToolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Đóng") {
                dismiss()
                Task {
                    await browser.syncSession()
                    browser.close()
                }
            }
        }
        ToolbarItem(placement: .principal) {
            // Luôn hiện tên trang đang mở, để biết mình đang ở trang trường hay trang ngân hàng.
            VStack(spacing: 0) {
                Text(page.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                if !browser.host.isEmpty {
                    Label(browser.host, systemImage: "lock.fill").font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
            }
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button { browser.goBack() } label: { Image(systemName: "chevron.backward") }
                .disabled(!browser.canGoBack)
                .accessibilityLabel("Quay lại")
            if browser.isLoading {
                ProgressView()
            } else {
                Menu {
                    Button("Tải lại", systemImage: "arrow.clockwise") { browser.reload() }
                    Button("In hoặc lưu PDF", systemImage: "printer") { browser.printPage() }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel("Thêm")
            }
        }
    }
}

extension View {
    /// Mở một trang của trường phủ toàn màn hình; đóng lại thì chạy `onClose`.
    func portalPage(_ page: Binding<PortalPage?>, onClose: @escaping @MainActor () async -> Void = {}) -> some View {
        fullScreenCover(item: page, onDismiss: { Task { await onClose() } }) { PortalPageView(page: $0) }
    }
}
