import SwiftUI
import WebKit

struct NoticesView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        PortalScreen(title: "Thông báo", loader: model.study.notices,
                     page: PortalPage(title: "Thông báo", path: "xemthongbao")) { groups, _ in
            if groups.isEmpty { EmptyCard(icon: "bell.slash", text: "Chưa có thông báo") }
            ForEach(groups) { group in
                SectionTitle(text: group.title)
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(group.items) { notice in
                        NavigationLink(value: StudyRoute.notice(notice)) { row(notice) }.buttonStyle(.plain)
                        if notice.id != group.items.last?.id { Divider() }
                    }
                }
                .glassCard()
            }
        }
    }

    private func row(_ notice: Notice) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            if !notice.isRead {
                Circle().fill(Color.accentColor).frame(width: 8, height: 8).accessibilityLabel("Chưa đọc")
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(notice.title).font(.subheadline.weight(notice.isRead ? .regular : .semibold)).multilineTextAlignment(.leading)
                if !notice.subtitle.isEmpty { Text(notice.subtitle).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.secondary)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}

extension Notice {
    var subtitle: String {
        [date.map { VN.format($0, "dd/MM/yyyy") } ?? "", sender].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

struct NoticeDetailView: View {
    @Environment(AppModel.self) private var model
    let notice: Notice
    @State private var html: String?
    @State private var failure: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(notice.title).font(.headline)
                if !notice.subtitle.isEmpty { Text(notice.subtitle).font(.caption).foregroundStyle(.secondary) }
            }
            .glassCard()
            if let html {
                HTMLView(html: html)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            } else {
                if let failure {
                    EmptyCard(icon: "wifi.exclamationmark", text: failure)
                    Button("Thử lại") { Task { await load() } }.buttonStyle(GlassButtonStyle(tint: .accentColor))
                } else {
                    EmptyCard(icon: "arrow.down.circle", text: "Đang tải…")
                }
                Spacer()
            }
        }
        .padding(.horizontal, 16)
        // Chừa chỗ cho thanh tab nổi.
        .padding(.bottom, 80)
        .background { GlassBackdrop() }
        .navigationTitle("Thông báo")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .task { await load() }
    }

    private func load() async {
        guard html == nil else { return }
        guard notice.isPost else {
            html = notice.html
            return
        }
        failure = nil
        let id = notice.id
        do {
            html = try await model.withPortal { try await $0.fetchPost(id) }
        } catch is CancellationError {
            // Đã rời màn hình.
        } catch {
            failure = error.localizedDescription
        }
    }
}

/// Hiện nội dung HTML của trường, không chạy mã trong đó; liên kết mở bằng Safari.
private struct HTMLView: UIViewRepresentable {
    let html: String

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.loadHTMLString("""
        <!doctype html><html lang="vi"><head><meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <style>
        body { font: -apple-system-body; margin: 16px; color: #111; background: #fff; overflow-wrap: anywhere; }
        img { max-width: 100%; height: auto; }
        table { display: block; overflow-x: auto; border-collapse: collapse; }
        </style></head><body>\(html)</body></html>
        """, baseURL: PortalClient.origin)
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate {
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
            guard navigationAction.navigationType == .linkActivated, let url = navigationAction.request.url else { return .allow }
            if ["https", "http", "mailto", "tel"].contains(url.scheme?.lowercased() ?? "") {
                _ = await UIApplication.shared.open(url)
            }
            return .cancel
        }
    }
}
