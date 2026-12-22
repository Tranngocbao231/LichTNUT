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
            Form {
                Section {
                    TextField("Mã sinh viên", text: $username)
                        .textContentType(.username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("Mật khẩu", text: $password)
                        .textContentType(.password)
                        .submitLabel(.go)
                        .onSubmit { if canSubmit { submit() } }
                    Toggle("Ghi nhớ đăng nhập", isOn: $remember)
                } header: {
                    Text("Tài khoản portal.tnut.edu.vn")
                } footer: {
                    Text("Mật khẩu chỉ gửi tới cổng sinh viên của trường. Khi bật ghi nhớ, mật khẩu được lưu trong Keychain của máy này để tự cập nhật lịch.")
                }

                if let message {
                    Section {
                        Label(message, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                }

                Section {
                    Button(action: submit) {
                        HStack {
                            Spacer()
                            if isWorking { ProgressView() } else { Text("Đăng nhập").bold() }
                            Spacer()
                        }
                    }
                    .disabled(!canSubmit)
                }

                Section {
                    Button("Đăng nhập trên trang của trường") { showsWebLogin = true }
                        .disabled(isWorking)
                } footer: {
                    Text("Dùng cách này nếu tài khoản bật xác thực OTP.")
                }
            }
            .navigationTitle("Lịch TNUT")
            .toolbar {
                if isSheet {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Đóng") { dismiss() }
                    }
                }
            }
            .sheet(isPresented: $showsWebLogin) {
                WebLoginView { if isSheet { dismiss() } }
            }
        }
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
