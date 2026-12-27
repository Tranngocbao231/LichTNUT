import SwiftUI

struct LoginView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    /// true khi mở dạng cửa sổ để đăng nhập lại.
    var isSheet = false

    @State private var username = ""
    @State private var password = ""
    @State private var remember = true
    @State private var isWorking = false
    @State private var message: String?
    @State private var showsWebLogin = false

    private var canSubmit: Bool {
        !username.trimmingCharacters(in: .whitespaces).isEmpty && !password.isEmpty && !isWorking
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    header
                    fields
                    if let message {
                        Label(message, systemImage: "exclamationmark.triangle.fill")
                            .font(.subheadline)
                            .glassCard(tint: .red)
                    }
                    Button(action: submit) {
                        if isWorking { ProgressView() } else { Text("Đăng nhập") }
                    }
                    .buttonStyle(GlassButtonStyle(tint: .accentColor))
                    .disabled(!canSubmit)

                    Button("Đăng nhập trên trang của trường") { showsWebLogin = true }
                        .buttonStyle(GlassButtonStyle())
                        .disabled(isWorking)
                    Text("Dùng cách này nếu tài khoản bật xác thực OTP.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .background { GlassBackdrop() }
            .toolbar {
                if isSheet {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Đóng") { dismiss() }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) { ThemeButton() }
            }
            .sheet(isPresented: $showsWebLogin) {
                WebLoginView { if isSheet { dismiss() } }
            }
        }
    }

    private var header: some View {
        VStack(spacing: 12) {
            Image(systemName: "calendar")
                .font(.system(size: 40, weight: .medium))
                .foregroundStyle(Color.accentColor)
                .frame(width: 92, height: 92)
                .glass(RoundedRectangle(cornerRadius: 28, style: .continuous), glint: true)
            Text("Lịch TNUT").font(.largeTitle.bold())
            Text("Đăng nhập bằng tài khoản portal.tnut.edu.vn")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.vertical, 20)
    }

    private var fields: some View {
        VStack(alignment: .leading, spacing: 14) {
            TextField("Mã sinh viên", text: $username)
                .textContentType(.username)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .frame(minHeight: 32)
            Divider()
            SecureField("Mật khẩu", text: $password)
                .textContentType(.password)
                .submitLabel(.go)
                .onSubmit { if canSubmit { submit() } }
                .frame(minHeight: 32)
            Divider()
            Toggle("Ghi nhớ đăng nhập", isOn: $remember)
            Text("Mật khẩu chỉ gửi tới cổng sinh viên của trường. Khi bật ghi nhớ, mật khẩu được lưu trong Keychain của máy này để tự cập nhật lịch.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .glassCard()
    }

    private func submit() {
        isWorking = true
        message = nil
        Task {
            do {
                try await model.signIn(username: username.trimmingCharacters(in: .whitespaces),
                                       password: password, remember: remember)
                if isSheet { dismiss() }
            } catch {
                message = error.localizedDescription
            }
            isWorking = false
        }
    }
}
