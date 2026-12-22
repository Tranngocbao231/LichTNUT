import SwiftUI

struct MainView: View {
    @State private var tab = AppTab.schedule

    var body: some View {
        TabView(selection: $tab) {
            ScheduleView().toolbar(.hidden, for: .tabBar).tag(AppTab.schedule)
            ExamsView().toolbar(.hidden, for: .tabBar).tag(AppTab.exams)
            StudyView().toolbar(.hidden, for: .tabBar).tag(AppTab.study)
            AccountView().toolbar(.hidden, for: .tabBar).tag(AppTab.account)
        }
        .overlay(alignment: .bottom) { GlassTabBar(selection: $tab) }
        .task { await Reminders.shared.prepare() }
    }
}

/// Thông báo lỗi và nút đăng nhập lại, hiện trên đầu mỗi màn hình.
struct StatusCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if model.errorMessage != nil || model.needsLogin {
            VStack(alignment: .leading, spacing: 12) {
                if let message = model.errorMessage {
                    Label(message, systemImage: "exclamationmark.triangle.fill").font(.subheadline)
                }
                if model.needsLogin { LoginAgainButton() }
            }
            .glassCard(tint: .orange)
        }
    }
}

struct LoginAgainButton: View {
    @State private var showsLogin = false

    var body: some View {
        Button("Đăng nhập lại") { showsLogin = true }
            .buttonStyle(GlassButtonStyle(tint: .accentColor))
            .sheet(isPresented: $showsLogin) { LoginView(isSheet: true) }
    }
}

// MARK: Lịch học

struct ScheduleView: View {
    @Environment(AppModel.self) private var model
    @State private var selectedDay = VN.calendar.startOfDay(for: Date())

    private var week: [Date] {
        let start = VN.startOfWeek(selectedDay)
        return (0..<7).map { VN.addDays($0, to: start) }
    }

    var body: some View {
        let items = model.snapshot?.classes(on: selectedDay) ?? []
        GlassScreen(title: "Lịch học") {
            weekCard
            SectionTitle(text: "\(VN.weekday(selectedDay)), \(VN.format(selectedDay, "dd/MM/yyyy"))")
            if items.isEmpty {
                EmptyCard(icon: model.snapshot == nil ? "arrow.down.circle" : "cup.and.saucer", text: emptyText)
            }
            ForEach(items) { ClassCard(item: $0, now: Date()) }
        }
        .sensoryFeedback(.selection, trigger: selectedDay)
    }

    private var emptyText: String {
        if model.snapshot != nil { return "Không có lịch học" }
        return model.isRefreshing ? "Đang tải lịch…" : "Chưa có dữ liệu. Kéo xuống để tải."
    }

    private var weekCard: some View {
        VStack(spacing: 12) {
            HStack {
                weekButton("chevron.left", label: "Tuần trước", offset: -7)
                Spacer()
                Button {
                    selectedDay = VN.calendar.startOfDay(for: Date())
                } label: {
                    VStack(spacing: 1) {
                        Text("\(VN.format(week[0], "dd/MM")) – \(VN.format(week[6], "dd/MM"))").font(.headline)
                        Text("Về hôm nay").font(.caption).foregroundStyle(Color.accentColor)
                    }
                }
                .buttonStyle(.plain)
                Spacer()
                weekButton("chevron.right", label: "Tuần sau", offset: 7)
            }
            HStack(spacing: 4) {
                ForEach(week, id: \.self) { dayButton($0) }
            }
        }
        .glassCard()
    }

    private func weekButton(_ icon: String, label: String, offset: Int) -> some View {
        Button {
            selectedDay = VN.addDays(offset, to: selectedDay)
        } label: {
            Image(systemName: icon)
                .font(.body.weight(.semibold))
                .frame(width: 40, height: 40)
                .glass(Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func dayButton(_ day: Date) -> some View {
        let isSelected = VN.calendar.isDate(day, inSameDayAs: selectedDay)
        let isToday = VN.calendar.isDate(day, inSameDayAs: Date())
        let hasClass = model.snapshot?.classes(on: day).isEmpty == false
        return Button {
            selectedDay = day
        } label: {
            VStack(spacing: 4) {
                Text(VN.shortWeekday(day)).font(.caption2.weight(.medium))
                Text(VN.format(day, "d")).font(.body.weight(isToday || isSelected ? .bold : .regular))
                Circle()
                    .fill(isSelected ? Color.white : Color.accentColor)
                    .frame(width: 5, height: 5)
                    .opacity(hasClass ? 1 : 0)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .foregroundStyle(isSelected ? Color.white : (isToday ? Color.accentColor : Color.primary))
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.accentColor.gradient)
                        .overlay {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(.white.opacity(0.5), lineWidth: 1)
                        }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(VN.weekday(day)) \(VN.format(day, "dd/MM"))\(hasClass ? ", có lịch học" : "")")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct ClassCard: View {
    let item: ClassSession
    let now: Date

    private var color: Color { item.isCancelled ? .gray : Color.subject(item.subject) }
    private var isNow: Bool { !item.isCancelled && item.hasExactTime && item.start <= now && item.end > now }

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                if item.hasExactTime {
                    Text(VN.time(item.start)).font(.headline.monospacedDigit())
                    Text(VN.time(item.end)).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                } else {
                    Text("Tiết").font(.caption).foregroundStyle(.secondary)
                    Text("\(item.firstPeriod)").font(.headline)
                }
            }
            .frame(width: 54, alignment: .leading)

            VStack(alignment: .leading, spacing: 5) {
                Text(item.subject).font(.headline).strikethrough(item.isCancelled)
                Text(item.periodText).font(.subheadline).foregroundStyle(.secondary)
                if !item.room.isEmpty {
                    Label(item.room, systemImage: "mappin.and.ellipse").font(.subheadline)
                }
                if !item.lecturer.isEmpty {
                    Label(item.lecturer, systemImage: "person").font(.subheadline).foregroundStyle(.secondary)
                }
                badge
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 14)
            .overlay(alignment: .leading) { Capsule().fill(color).frame(width: 4) }
        }
        .glassCard(tint: color)
    }

    @ViewBuilder
    private var badge: some View {
        if item.isCancelled {
            Text("Nghỉ học").font(.caption.bold()).foregroundStyle(.red)
        } else if isNow {
            Text("Đang học").font(.caption.bold()).foregroundStyle(.green)
        } else if item.isMakeup {
            Text("Học bù").font(.caption.bold()).foregroundStyle(.orange)
        }
    }
}

// MARK: Lịch thi

struct ExamsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let now = Date()
        let all = model.snapshot?.exams ?? []
        let upcoming = model.snapshot?.upcomingExams(from: now) ?? []
        let undated = all.filter { $0.start == nil }
        let past = all.filter { exam in exam.end.map { $0 <= now } ?? false }

        GlassScreen(title: "Lịch thi") {
            if upcoming.isEmpty {
                EmptyCard(icon: "checkmark.seal", text: "Chưa có lịch thi sắp tới")
            } else {
                SectionTitle(text: "Sắp thi")
                ForEach(upcoming) { ExamCard(exam: $0, now: now) }
            }
            if !undated.isEmpty {
                SectionTitle(text: "Chưa xếp ngày")
                ForEach(undated) { ExamCard(exam: $0, now: now) }
            }
            if !past.isEmpty {
                SectionTitle(text: "Đã thi")
                ForEach(Array(past.reversed())) { ExamCard(exam: $0, now: now).opacity(0.7) }
            }
        }
    }
}

struct ExamCard: View {
    let exam: Exam
    let now: Date

    private var isUpcoming: Bool { exam.end.map { $0 > now } ?? false }

    private var details: [String] {
        var parts: [String] = []
        if !exam.room.isEmpty { parts.append("Phòng \(exam.room)") }
        if !exam.place.isEmpty { parts.append(exam.place) }
        if !exam.candidateNumber.isEmpty { parts.append("SBD \(exam.candidateNumber)") }
        if let minutes = exam.minutes { parts.append("\(minutes) phút") }
        if !exam.form.isEmpty { parts.append(exam.form) }
        return parts
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(exam.subject).font(.headline)
                Spacer()
                if isUpcoming, let start = exam.start {
                    Text(VN.countdown(to: start, now: now))
                        .font(.caption.bold())
                        .foregroundStyle(.red)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .glass(Capsule(), tint: .red)
                }
            }
            if let start = exam.start {
                Text("\(VN.weekday(start)), \(VN.format(start, "dd/MM/yyyy")) · \(exam.timeText)").font(.subheadline)
            }
            if !details.isEmpty {
                Text(details.joined(separator: " · ")).font(.subheadline).foregroundStyle(.secondary)
            }
            if exam.isMidterm { Text("Thi giữa kỳ").font(.caption).foregroundStyle(.secondary) }
            if !exam.note.isEmpty { Text(exam.note).font(.caption).foregroundStyle(.secondary) }
        }
        .glassCard(tint: isUpcoming ? Color.subject(exam.subject) : nil)
    }
}

// MARK: Tài khoản

struct AccountView: View {
    @Environment(AppModel.self) private var model
    @State private var confirmsSignOut = false

    var body: some View {
        GlassScreen(title: "Tài khoản") {
            VStack(alignment: .leading, spacing: 12) {
                Label(model.session?.displayName ?? "", systemImage: "graduationcap.fill").font(.headline)
                if let updated = model.snapshot?.updatedAt {
                    Text("Cập nhật lúc \(VN.format(updated, "HH:mm dd/MM/yyyy"))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Button("Cập nhật ngay") { Task { await model.refresh() } }
                    .buttonStyle(GlassButtonStyle(tint: .accentColor))
                    .disabled(model.isRefreshing)
            }
            .glassCard()

            SectionTitle(text: "Thông báo")
            ReminderCard()

            SectionTitle(text: "Widget")
            WidgetCard()

            Button("Đăng xuất") { confirmsSignOut = true }
                .buttonStyle(GlassButtonStyle(tint: .red))
                .padding(.top, 8)
                .confirmationDialog("Đăng xuất và xoá lịch đã lưu trên máy?", isPresented: $confirmsSignOut,
                                    titleVisibility: .visible) {
                    Button("Đăng xuất", role: .destructive) { model.signOut() }
                }
            Text("Ứng dụng cá nhân, không phải sản phẩm chính thức của trường.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
        }
    }
}

struct ReminderCard: View {
    @Environment(\.openURL) private var openURL
    private let reminders = Reminders.shared

    private var time: Binding<Date> {
        Binding {
            VN.date(VN.calendar.startOfDay(for: Date()), minutes: reminders.minutes)
        } set: { value in
            let parts = VN.calendar.dateComponents([.hour, .minute], from: value)
            reminders.setMinutes((parts.hour ?? 20) * 60 + (parts.minute ?? 0))
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle("Nhắc trước ngày học", isOn: Binding { reminders.isEnabled } set: { reminders.setEnabled($0) })
                .font(.headline)
            if reminders.isEnabled {
                if reminders.status == .denied {
                    Text("Thông báo đang bị tắt trong Cài đặt của iPhone.").font(.subheadline).foregroundStyle(.secondary)
                    Button("Mở Cài đặt") {
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                    }
                    .buttonStyle(GlassButtonStyle(tint: .orange))
                } else {
                    DatePicker("Giờ nhắc hôm trước", selection: time, displayedComponents: .hourAndMinute)
                        .environment(\.timeZone, VN.timeZone)
                        .environment(\.locale, Locale(identifier: "vi_VN"))
                    Text(nextText).font(.subheadline).foregroundStyle(.secondary)
                    Button("Gửi thử thông báo") { Task { await reminders.sendTest() } }
                        .buttonStyle(GlassButtonStyle(tint: .accentColor))
                }
            }
        }
        .glassCard()
    }

    private var nextText: String {
        guard let date = reminders.nextDate else { return "Chưa có ngày học nào sắp tới để nhắc." }
        return "Lần nhắc tới: \(VN.format(date, "HH:mm")), \(VN.weekday(date)) \(VN.format(date, "dd/MM"))"
    }
}

struct WidgetCard: View {
    @Environment(AppModel.self) private var model
    @State private var diagnosis = WidgetDiagnosis.run()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !diagnosis.hasWidget {
                Label("Bản cài này không có widget", systemImage: "xmark.circle.fill").foregroundStyle(.red).font(.headline)
                Text("Công cụ cài đã gỡ mất widget. Hãy cài lại và tắt tuỳ chọn gỡ app extension/plugin.").font(.subheadline)
            } else {
                if let date = model.widgetReceivedAt {
                    Label("Widget đã nhận lịch", systemImage: "checkmark.circle.fill").foregroundStyle(.green).font(.headline)
                    Text("Lần gần nhất: \(VN.format(date, "HH:mm:ss dd/MM/yyyy"))").font(.subheadline)
                } else {
                    Label("Widget chưa lấy lịch", systemImage: "clock.fill").foregroundStyle(.orange).font(.headline)
                    Text("Nhấn giữ màn hình chính, chọn Sửa → Thêm tiện ích, tìm “Lịch TNUT”. Thêm xong, mở lại ứng dụng này vài giây.")
                        .font(.subheadline)
                }
                Button("Làm mới widget") { model.reloadWidgets() }
                    .buttonStyle(GlassButtonStyle(tint: .accentColor))
            }
            DisclosureGroup("Chi tiết kỹ thuật") {
                Text(diagnosis.details)
                    .font(.caption.monospaced())
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 6)
            }
            .font(.subheadline)
        }
        .glassCard()
    }
}
