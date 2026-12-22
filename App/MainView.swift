import SwiftUI

struct MainView: View {
    var body: some View {
        TabView {
            ScheduleView()
                .tabItem { Label("Lịch học", systemImage: "calendar") }
            ExamsView()
                .tabItem { Label("Lịch thi", systemImage: "pencil.and.list.clipboard") }
            SettingsView()
                .tabItem { Label("Tài khoản", systemImage: "person.crop.circle") }
        }
    }
}

/// Thông báo lỗi và nút đăng nhập lại, hiện trên đầu mỗi danh sách.
struct StatusSection: View {
    @Environment(AppModel.self) private var model
    @State private var showsLogin = false

    var body: some View {
        if model.errorMessage != nil || model.needsLogin {
            Section {
                if let message = model.errorMessage {
                    Label(message, systemImage: "exclamationmark.triangle.fill")
                        .font(.subheadline)
                        .foregroundStyle(.orange)
                }
                if model.needsLogin {
                    Button("Đăng nhập lại") { showsLogin = true }
                        .sheet(isPresented: $showsLogin) { LoginView(isSheet: true) }
                }
            }
        }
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
        NavigationStack {
            List {
                StatusSection()
                Section {
                    let items = model.snapshot?.classes(on: selectedDay) ?? []
                    if items.isEmpty {
                        Text(emptyText).foregroundStyle(.secondary)
                    }
                    ForEach(items) { ClassRow(item: $0) }
                } header: {
                    Text("\(VN.weekday(selectedDay)), \(VN.format(selectedDay, "dd/MM/yyyy"))")
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) { weekBar }
            .refreshable { await Task { await model.refresh() }.value }
            .navigationTitle("Lịch học")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if model.isRefreshing { ProgressView() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Hôm nay") { selectedDay = VN.calendar.startOfDay(for: Date()) }
                }
            }
        }
    }

    private var emptyText: String {
        if model.snapshot != nil { return "Không có lịch học" }
        return model.isRefreshing ? "Đang tải lịch…" : "Chưa có dữ liệu. Kéo xuống để tải."
    }

    private var weekBar: some View {
        HStack(spacing: 2) {
            weekButton("chevron.left", label: "Tuần trước", offset: -7)
            ForEach(week, id: \.self) { day in
                dayButton(day)
            }
            weekButton("chevron.right", label: "Tuần sau", offset: 7)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 8)
        .background(.bar)
    }

    private func weekButton(_ icon: String, label: String, offset: Int) -> some View {
        Button {
            selectedDay = VN.addDays(offset, to: selectedDay)
        } label: {
            Image(systemName: icon).frame(width: 28, height: 44)
        }
        .accessibilityLabel(label)
    }

    private func dayButton(_ day: Date) -> some View {
        let isSelected = VN.calendar.isDate(day, inSameDayAs: selectedDay)
        let isToday = VN.calendar.isDate(day, inSameDayAs: Date())
        let hasClass = model.snapshot?.classes(on: day).isEmpty == false
        return Button {
            selectedDay = day
        } label: {
            VStack(spacing: 3) {
                Text(VN.shortWeekday(day)).font(.caption2)
                Text(VN.format(day, "d")).font(.callout.weight(isToday ? .bold : .regular))
                Circle()
                    .fill(isSelected ? Color.white : Color.accentColor)
                    .frame(width: 5, height: 5)
                    .opacity(hasClass ? 1 : 0)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 5)
            .foregroundStyle(isSelected ? Color.white : (isToday ? Color.accentColor : Color.primary))
            .background(isSelected ? Color.accentColor : Color.clear, in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(VN.weekday(day)) \(VN.format(day, "dd/MM"))\(hasClass ? ", có lịch học" : "")")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct ClassRow: View {
    let item: ClassSession

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            RoundedRectangle(cornerRadius: 2)
                .fill(item.isCancelled ? Color.gray : Color.subject(item.subject))
                .frame(width: 4)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.subject)
                    .font(.headline)
                    .strikethrough(item.isCancelled)
                Text(item.hasExactTime ? "\(item.timeText) · \(item.periodText)" : item.periodText)
                    .font(.subheadline)
                if !item.room.isEmpty {
                    Label(item.room, systemImage: "mappin.and.ellipse").font(.subheadline)
                }
                if !item.lecturer.isEmpty {
                    Label(item.lecturer, systemImage: "person").font(.subheadline).foregroundStyle(.secondary)
                }
                if item.isCancelled {
                    Text("Nghỉ học").font(.caption.bold()).foregroundStyle(.red)
                } else if item.isMakeup {
                    Text("Học bù").font(.caption.bold()).foregroundStyle(.orange)
                }
            }
        }
        .padding(.vertical, 4)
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

        NavigationStack {
            List {
                StatusSection()
                Section("Sắp thi") {
                    if upcoming.isEmpty { Text("Chưa có lịch thi").foregroundStyle(.secondary) }
                    ForEach(upcoming) { ExamRow(exam: $0, now: now) }
                }
                if !undated.isEmpty {
                    Section("Chưa xếp ngày") { ForEach(undated) { ExamRow(exam: $0, now: now) } }
                }
                if !past.isEmpty {
                    Section("Đã thi") { ForEach(past.reversed()) { ExamRow(exam: $0, now: now) } }
                }
            }
            .refreshable { await Task { await model.refresh() }.value }
            .navigationTitle("Lịch thi")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

struct ExamRow: View {
    let exam: Exam
    let now: Date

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
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(exam.subject).font(.headline)
                Spacer()
                if let start = exam.start, let end = exam.end, end > now {
                    Text(VN.countdown(to: start, now: now)).font(.caption.bold()).foregroundStyle(.red)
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
        .padding(.vertical, 4)
    }
}

// MARK: Tài khoản

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var confirmsSignOut = false

    var body: some View {
        NavigationStack {
            List {
                StatusSection()
                Section {
                    LabeledContent("Sinh viên", value: model.session?.displayName ?? "")
                    if let updated = model.snapshot?.updatedAt {
                        LabeledContent("Cập nhật lúc", value: VN.format(updated, "HH:mm dd/MM/yyyy"))
                    }
                    Button("Cập nhật ngay") { Task { await model.refresh() } }
                        .disabled(model.isRefreshing)
                }
                Section("Widget") {
                    if SnapshotStore.isShared {
                        Text("Nhấn giữ màn hình chính, chọn Sửa → Thêm tiện ích, rồi tìm “Lịch TNUT”.")
                    } else {
                        Label("Bản cài này thiếu quyền App Group nên widget không đọc được lịch. Hãy cài lại theo hướng dẫn.",
                              systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    }
                }
                Section {
                    Button("Đăng xuất", role: .destructive) { confirmsSignOut = true }
                } footer: {
                    Text("Ứng dụng cá nhân, không phải sản phẩm chính thức của trường.")
                }
            }
            .navigationTitle("Tài khoản")
            .navigationBarTitleDisplayMode(.inline)
            .confirmationDialog("Đăng xuất và xoá lịch đã lưu trên máy?", isPresented: $confirmsSignOut,
                                titleVisibility: .visible) {
                Button("Đăng xuất", role: .destructive) { model.signOut() }
            }
        }
    }
}
