import SwiftUI
import WebKit

/// Mở trang thật của trường để đăng nhập (có OTP), rồi lấy phiên mà trang lưu trong sessionStorage.
struct WebLoginView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let onSignedIn: () -> Void

    @State private var webView: WKWebView = {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        return WKWebView(frame: .zero, configuration: configuration)
    }()
    @State private var status = "Đăng nhập, ứng dụng sẽ tự nhận khi xong."

    var body: some View {
        NavigationStack {
            WebViewContainer(webView: webView)
                .safeAreaInset(edge: .bottom) {
                    Text(status)
                        .font(.footnote)
                        .frame(maxWidth: .infinity)
                        .padding(8)
                        .background(.bar)
                }
                .navigationTitle("portal.tnut.edu.vn")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Đóng") { dismiss() }
                    }
                }
        }
        .interactiveDismissDisabled()
        .task {
            webView.load(URLRequest(url: PortalClient.origin))
            await waitForSession()
        }
    }

    private func waitForSession() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(1.5))
            guard let session = await readSession() else { continue }
            do {
                try await model.adopt(session)
                dismiss()
                onSignedIn()
                return
            } catch PortalError.otpRequired {
                status = "Hãy nhập mã OTP trên trang để tiếp tục."
            } catch {
                status = error.localizedDescription
            }
            try? await Task.sleep(for: .seconds(3))
        }
    }

    private func readSession() async -> PortalSession? {
        // Chỉ đọc khi đang ở đúng trang của trường.
        guard webView.url?.host() == PortalClient.origin.host() else { return nil }
        let script = "sessionStorage.getItem('otp') === '1' ? null : sessionStorage.getItem('CURRENT_USER')"
        guard let text = try? await webView.evaluateJavaScript(script) as? String,
              let json = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? JSONObject else { return nil }
        return PortalSession(json: json)
    }
}

private struct WebViewContainer: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
