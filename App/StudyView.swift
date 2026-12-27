import SwiftUI

/// Các màn hình có sẵn trong ứng dụng. Những mục khác của cổng mở bằng trang của trường.
enum StudyRoute: Hashable {
    case grades, fees, programs, notices
    case feeDetail(FeePeriod)
    case notice(Notice)

    init?(portalPath: String) {
        switch portalPath.lowercased() {
        case "diem": self = .grades
        case "hocphi": self = .fees
        case "ctdt": self = .programs
        case "xemthongbao": self = .notices
        default: return nil
        }
    }
}

/// Tab "Học vụ": lối tắt tới các mục hay dùng và danh sách đầy đủ lấy từ menu của cổng.
struct StudyView: View {
    @Environment(AppModel.self) private var model
    @State private var page: PortalPage?
    @State private var search = ""

    var body: some View {
        let menu = model.study.menu
        NavigationStack {
            GlassPage(title: "Học vụ", isLoading: menu.isLoading, showsTheme: true, refresh: { await menu.reload() }) {
                StatusCard()
                shortcuts
                Button("Đóng học phí") { page = .payment }
                    .buttonStyle(GlassButtonStyle(tint: .green))

                SectionTitle(text: "Tất cả chức năng của cổng")
                if let entries = menu.value, !entries.isEmpty {
                    searchField
                    MenuList(entries: matches(in: entries)) { page = PortalPage($0) }
                } else if let error = menu.error {
                    EmptyCard(icon: "wifi.exclamationmark", text: error.localizedDescription)
                } else {
                    EmptyCard(icon: "square.grid.2x2", text: menu.isLoading ? "Đang tải danh sách…" : "Kéo xuống để tải danh sách.")
                }
                Button("Mở trang chủ của cổng") { page = .home }
                    .buttonStyle(GlassButtonStyle())
            }
            .navigationDestination(for: StudyRoute.self) { route in
                switch route {
                case .grades: GradesView()
                case .fees: FeesView()
                case .programs: ProgramsView()
                case .notices: NoticesView()
                case .feeDetail(let period): FeeDetailView(period: period)
                case .notice(let notice): NoticeDetailView(notice: notice)
                }
            }
        }
        // Đăng nhập lại thì về màn hình đầu, để không còn chi tiết của phiên hoặc tài khoản trước.
        .id(ObjectIdentifier(model.study))
        .task(id: ObjectIdentifier(menu)) { await menu.loadIfNeeded() }
        .portalPage($page) { await reloadAfterPage() }
    }

    /// Vừa đóng tiền hoặc làm khảo sát trên trang của trường thì số liệu cũ không còn đúng.
    private func reloadAfterPage() async {
        let study = model.study
        await study.menu.reload()
        if study.fees.value != nil { await study.fees.reload() }
        if study.grades.value != nil { await study.grades.reload() }
    }

    private var shortcuts: some View {
        let grades = model.study.grades.value?.latest
        let fees = model.study.fees.value
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
            ShortcutTile(route: .grades, title: "Điểm", icon: "chart.bar.fill", color: .blue,
                         detail: grades.flatMap(\.shortAverage) ?? "Theo từng học kỳ")
            ShortcutTile(route: .fees, title: "Học phí", icon: "creditcard.fill", color: .green,
                         detail: fees.flatMap { $0.showsTotals ? "Còn nợ \(VN.money($0.debt))" : nil } ?? "Đã đóng, còn nợ")
            ShortcutTile(route: .programs, title: "Chương trình", icon: "list.bullet.rectangle.fill", color: .purple,
                         detail: "Môn đã và chưa đạt")
            ShortcutTile(route: .notices, title: "Thông báo", icon: "bell.fill", color: .orange,
                         detail: "Từ nhà trường")
        }
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Tìm chức năng", text: $search)
                .autocorrectionDisabled()
                .submitLabel(.search)
            if !search.isEmpty {
                Button { search = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Xoá nội dung tìm")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .glass(Capsule())
    }

    private func matches(in entries: [MenuEntry]) -> [MenuEntry] {
        let key = VN.searchKey(search)
        return key.isEmpty ? entries : entries.filter { VN.searchKey("\($0.title) \($0.group)").contains(key) }
    }
}

extension GradeSemester {
    /// "Tích luỹ 7.8 · 3.1", bỏ phần trường không hiện.
    var shortAverage: String? {
        let parts = [cumulative10, cumulative4].filter { !$0.isEmpty }
        return parts.isEmpty ? nil : "Tích luỹ \(parts.joined(separator: " · "))"
    }
}

private struct ShortcutTile: View {
    let route: StudyRoute
    let title: String
    let icon: String
    let color: Color
    let detail: String

    var body: some View {
        NavigationLink(value: route) {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: icon).font(.title2).foregroundStyle(color)
                Text(title).font(.headline)
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(2, reservesSpace: true)
            }
            .multilineTextAlignment(.leading)
            .glassCard(tint: color)
        }
        .buttonStyle(.plain)
    }
}

private struct MenuGroup: Identifiable {
    var name: String
    var items: [MenuEntry]

    var id: String { name }
}

private struct MenuList: View {
    let entries: [MenuEntry]
    let open: (MenuEntry) -> Void

    /// Gom theo nhóm, giữ thứ tự của cổng.
    private var groups: [MenuGroup] {
        var result: [MenuGroup] = []
        for entry in entries {
            if let index = result.firstIndex(where: { $0.name == entry.group }) {
                result[index].items.append(entry)
            } else {
                result.append(MenuGroup(name: entry.group, items: [entry]))
            }
        }
        return result
    }

    var body: some View {
        if entries.isEmpty { EmptyCard(icon: "magnifyingglass", text: "Không có chức năng nào khớp") }
        ForEach(groups) { group in
            VStack(alignment: .leading, spacing: 0) {
                if !group.name.isEmpty {
                    Text(group.name).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary).padding(.bottom, 6)
                }
                ForEach(group.items) { entry in
                    row(entry)
                    if entry.id != group.items.last?.id { Divider() }
                }
            }
            .glassCard()
        }
    }

    @ViewBuilder
    private func row(_ entry: MenuEntry) -> some View {
        if let route = StudyRoute(portalPath: entry.url) {
            NavigationLink(value: route) { label(entry, icon: "chevron.right") }.buttonStyle(.plain)
        } else {
            Button { open(entry) } label: { label(entry, icon: "globe") }.buttonStyle(.plain)
        }
    }

    private func label(_ entry: MenuEntry, icon: String) -> some View {
        HStack {
            Text(entry.title).multilineTextAlignment(.leading)
            Spacer()
            Image(systemName: icon).font(.footnote).foregroundStyle(.secondary)
        }
        .padding(.vertical, 11)
        .contentShape(Rectangle())
    }
}

// MARK: - Khung chung cho một mục của cổng

/// Tải dữ liệu, hiện lỗi của cổng, và luôn có lối sang trang gốc của trường.
struct PortalScreen<Value: Sendable, Content: View>: View {
    @State private var openedPage: PortalPage?
    let title: String
    let loader: PortalLoader<Value>
    let page: PortalPage
    /// Tham số thứ hai mở một trang của trường.
    private let content: (Value, @escaping (PortalPage) -> Void) -> Content

    init(title: String, loader: PortalLoader<Value>, page: PortalPage,
         @ViewBuilder content: @escaping (Value, @escaping (PortalPage) -> Void) -> Content) {
        self.title = title
        self.loader = loader
        self.page = page
        self.content = content
    }

    var body: some View {
        GlassPage(title: title, isLoading: loader.isLoading, refresh: { await loader.reload() }) {
            if let error = loader.error {
                PortalErrorCard(error: error) { openedPage = $0 }
            }
            if let value = loader.value {
                content(value) { openedPage = $0 }
            } else if loader.error == nil {
                EmptyCard(icon: "arrow.down.circle", text: "Đang tải…")
            }
            Button("Xem trên trang của trường") { openedPage = page }
                .buttonStyle(GlassButtonStyle())
        }
        .task(id: ObjectIdentifier(loader)) { await loader.loadIfNeeded() }
        // Vừa đóng tiền hoặc làm khảo sát xong thì số liệu đã khác.
        .portalPage($openedPage) { await loader.reload() }
    }
}

struct PortalErrorCard: View {
    @Environment(AppModel.self) private var model
    let error: Error
    let open: (PortalPage) -> Void

    private var needsSurvey: Bool { (error as? PortalError) == .surveyRequired }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(error.localizedDescription, systemImage: needsSurvey ? "lock.fill" : "exclamationmark.triangle.fill")
                .font(.subheadline)
            if needsSurvey {
                Button("Làm khảo sát") { open(.survey) }.buttonStyle(GlassButtonStyle(tint: .accentColor))
            }
            if model.needsLogin { LoginAgainButton() }
        }
        .glassCard(tint: .orange)
    }
}

struct StatTile: View {
    let title: String
    let value: String
    var color: Color = .primary

    var body: some View {
        VStack(spacing: 3) {
            Text(value.isEmpty ? "–" : value)
                .font(.title3.bold().monospacedDigit())
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text(title).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Điểm

struct GradesView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        PortalScreen(title: "Điểm", loader: model.study.grades, page: PortalPage(title: "Xem điểm", path: "diem")) { report, open in
            if report.needsSurvey {
                VStack(alignment: .leading, spacing: 12) {
                    Label("Trường đang khoá điểm một số môn tới khi bạn làm xong khảo sát đánh giá.", systemImage: "lock.fill")
                        .font(.subheadline)
                    Button("Làm khảo sát") { open(.survey) }.buttonStyle(GlassButtonStyle(tint: .accentColor))
                }
                .glassCard(tint: .orange)
            }
            if !report.notice.isEmpty { Text(report.notice).font(.subheadline).glassCard() }
            if let latest = report.latest {
                HStack(alignment: .top) {
                    if !latest.cumulative10.isEmpty { StatTile(title: "Tích luỹ hệ 10", value: latest.cumulative10, color: .blue) }
                    if !latest.cumulative4.isEmpty { StatTile(title: "Tích luỹ hệ 4", value: latest.cumulative4, color: .blue) }
                    StatTile(title: "Tín chỉ đạt", value: latest.cumulativeCredits)
                }
                .glassCard(tint: .blue)
            }
            if report.semesters.isEmpty { EmptyCard(icon: "chart.bar", text: "Chưa có điểm") }
            ForEach(report.semesters) { semester in
                GradeSemesterCard(semester: semester, isOpen: semester.id == report.semesters.first?.id)
            }
        }
    }
}

struct GradeSemesterCard: View {
    let semester: GradeSemester
    @State private var isOpen: Bool

    init(semester: GradeSemester, isOpen: Bool) {
        self.semester = semester
        _isOpen = State(initialValue: isOpen)
    }

    private var averages: String {
        var parts: [String] = []
        if !semester.average10.isEmpty { parts.append("TB hệ 10: \(semester.average10)") }
        if !semester.average4.isEmpty { parts.append("hệ 4: \(semester.average4)") }
        if !semester.credits.isEmpty { parts.append("đạt \(semester.credits) tín chỉ") }
        return parts.joined(separator: " · ")
    }

    private var extras: [String] {
        var lines: [String] = []
        if !semester.rank.isEmpty { lines.append("Xếp loại: \(semester.rank)") }
        if !semester.conduct.isEmpty {
            lines.append("Rèn luyện: \(semester.conduct)" + (semester.conductRank.isEmpty ? "" : " (\(semester.conductRank))"))
        }
        if !semester.warning.isEmpty { lines.append("Cảnh báo học tập: \(semester.warning)") }
        if !semester.note.isEmpty { lines.append(semester.note) }
        return lines
    }

    var body: some View {
        DisclosureGroup(isExpanded: $isOpen) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(semester.subjects) { subject in
                    GradeRow(item: subject)
                    if subject.id != semester.subjects.last?.id { Divider() }
                }
                if !extras.isEmpty {
                    Text(extras.joined(separator: "\n")).font(.caption).foregroundStyle(.secondary).padding(.top, 10)
                }
            }
            .padding(.top, 8)
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(semester.name).font(.headline).foregroundStyle(Color.primary)
                if !averages.isEmpty { Text(averages).font(.caption).foregroundStyle(.secondary) }
            }
            .multilineTextAlignment(.leading)
        }
        .glassCard()
    }
}

struct GradeRow: View {
    let item: GradeItem

    private var details: String {
        var parts: [String] = []
        if !item.credits.isEmpty { parts.append("\(item.credits) tín chỉ") }
        for part in item.parts {
            parts.append(part.name + (part.weight.isEmpty ? "" : " \(part.weight)%") + ": \(part.score)")
        }
        if !item.exam.isEmpty { parts.append("Thi: \(item.exam)") }
        if !item.total4.isEmpty { parts.append("Hệ 4: \(item.total4)") }
        return parts.joined(separator: " · ")
    }

    private var color: Color {
        switch item.passed {
        case true?: return .green
        case false?: return .red
        default: return .primary
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(item.name).font(.subheadline.weight(.medium))
                if !details.isEmpty { Text(details).font(.caption).foregroundStyle(.secondary) }
                if item.passed == false { Text("Chưa đạt").font(.caption.bold()).foregroundStyle(.red) }
            }
            Spacer(minLength: 8)
            if item.isLocked {
                Image(systemName: "lock.fill").foregroundStyle(.secondary).accessibilityLabel("Điểm đang bị khoá")
            } else {
                VStack(alignment: .trailing, spacing: 2) {
                    // Chưa có điểm tổng kết thì để gạch ngang.
                    Text(item.letter.isEmpty ? (item.total10.isEmpty ? "–" : item.total10) : item.letter)
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(color)
                    if !item.letter.isEmpty, !item.total10.isEmpty {
                        Text(item.total10).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(.vertical, 9)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Học phí

struct FeesView: View {
    @Environment(AppModel.self) private var model

    /// Các mục tiền nong khác, chỉ hiện khi cổng mở cho tài khoản này.
    private var related: [MenuEntry] {
        let paths = ["lietkegiaodich", "inphieunoptien", "hoadondientu"]
        return (model.study.menu.value ?? []).filter { entry in paths.contains { entry.url.lowercased().hasPrefix($0) } }
    }

    var body: some View {
        PortalScreen(title: "Học phí", loader: model.study.fees, page: PortalPage(title: "Học phí", path: "hocphi")) { fees, open in
            if fees.showsTotals {
                HStack(alignment: .top) {
                    StatTile(title: "Phải đóng", value: VN.money(fees.due))
                    StatTile(title: "Đã đóng", value: VN.money(fees.paid), color: .green)
                    StatTile(title: "Còn nợ", value: VN.money(fees.debt), color: fees.debt > 0 ? .red : .primary)
                }
                .glassCard(tint: .green)
            }
            if !fees.notice.isEmpty { Text(fees.notice).font(.subheadline).glassCard(tint: .orange) }

            SectionTitle(text: "Thanh toán")
            PaymentCard(payment: fees.payment) { open(.payment) }
            ForEach(related) { entry in
                Button(entry.title) { open(PortalPage(entry)) }.buttonStyle(GlassButtonStyle())
            }

            if !fees.semesters.isEmpty { SectionTitle(text: "Từng học kỳ") }
            ForEach(fees.semesters) { FeeSemesterCard(semester: $0) }

            if !fees.periods.isEmpty {
                SectionTitle(text: "Chi tiết từng khoản")
                VStack(spacing: 0) {
                    ForEach(fees.periods) { period in
                        NavigationLink(value: StudyRoute.feeDetail(period)) {
                            HStack {
                                Text(period.name.isEmpty ? period.key : period.name).multilineTextAlignment(.leading)
                                Spacer()
                                Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 11)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        if period.id != fees.periods.last?.id { Divider() }
                    }
                }
                .glassCard()
            }
        }
    }
}

struct PaymentCard: View {
    let payment: PaymentInfo?
    let pay: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let payment {
                if payment.slips.isEmpty {
                    Label("Không có phiếu nào cần nộp", systemImage: "checkmark.circle.fill").font(.headline)
                }
                ForEach(payment.slips) { slip in
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(slip.content.isEmpty ? "Phiếu báo học phí" : slip.content).font(.subheadline)
                            if !slip.number.isEmpty { Text("Số phiếu \(slip.number)").font(.caption).foregroundStyle(.secondary) }
                        }
                        Spacer()
                        Text(VN.money(slip.amount)).font(.subheadline.bold().monospacedDigit())
                    }
                }
                if payment.slips.count > 1 {
                    HStack {
                        Text("Tổng").font(.headline)
                        Spacer()
                        Text(VN.money(payment.total)).font(.headline.monospacedDigit())
                    }
                }
                if !payment.isOpen {
                    Text("Cổng đang ngoài thời gian nhận thanh toán online.").font(.subheadline).foregroundStyle(.orange)
                }
                if !payment.notice.isEmpty { Text(payment.notice).font(.subheadline).foregroundStyle(.secondary) }
            }
            Button("Đóng học phí", action: pay).buttonStyle(GlassButtonStyle(tint: .green))
            Text("Bạn chọn phiếu và trả tiền trên trang của trường và ngân hàng. Ứng dụng không giữ thông tin thẻ.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .glassCard()
    }
}

struct AmountRow: View {
    let title: String
    let amount: Double
    var color: Color = .primary

    var body: some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer()
            Text(VN.money(amount)).monospacedDigit().foregroundStyle(color)
        }
        .font(.subheadline)
    }
}

struct FeeSemesterCard: View {
    let semester: FeeSemester

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(semester.name.isEmpty ? "Khoản khác" : semester.name).font(.headline)
            if !semester.group.isEmpty { Text(semester.group).font(.caption).foregroundStyle(.secondary) }
            AmountRow(title: "Học phí", amount: semester.tuition)
            if semester.discount != 0 { AmountRow(title: "Miễn giảm, hỗ trợ", amount: semester.discount) }
            AmountRow(title: "Phải đóng", amount: semester.due)
            AmountRow(title: "Đã đóng", amount: semester.paid, color: .green)
            AmountRow(title: "Còn nợ", amount: semester.debt, color: semester.debt > 0 ? .red : .primary)
            if !semester.note.isEmpty { Text(semester.note).font(.caption).foregroundStyle(.secondary) }
        }
        .glassCard(tint: semester.debt > 0 ? .red : nil)
    }
}

struct FeeDetailView: View {
    let period: FeePeriod
    @State private var loader: PortalLoader<FeeDetail>

    init(period: FeePeriod) {
        self.period = period
        _loader = State(initialValue: PortalLoader { try await $0.fetchFeeDetail(period) })
    }

    var body: some View {
        PortalScreen(title: period.name.isEmpty ? "Chi tiết" : period.name, loader: loader,
                     page: PortalPage(title: "Học phí", path: "hocphi")) { detail, _ in
            if detail.oldDebt != 0 { AmountRow(title: "Nợ cũ", amount: detail.oldDebt).glassCard() }
            lines("Phải đóng", detail.charges)
            lines("Đã đóng", detail.payments)
            if detail.charges.isEmpty, detail.payments.isEmpty {
                EmptyCard(icon: "tray", text: "Học kỳ này chưa có khoản nào")
            }
        }
    }

    @ViewBuilder
    private func lines(_ title: String, _ items: [FeeLine]) -> some View {
        if !items.isEmpty {
            SectionTitle(text: title)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(items) { item in
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name).font(.subheadline)
                            let details = describe(item)
                            if !details.isEmpty { Text(details).font(.caption).foregroundStyle(.secondary) }
                        }
                        Spacer()
                        Text(VN.money(item.amount)).font(.subheadline.bold().monospacedDigit())
                    }
                    .padding(.vertical, 9)
                    if item.id != items.last?.id { Divider() }
                }
                AmountRow(title: "Tổng", amount: items.reduce(0) { $0 + $1.amount }).padding(.top, 8)
            }
            .glassCard()
        }
    }

    private func describe(_ item: FeeLine) -> String {
        var parts: [String] = []
        if !item.code.isEmpty { parts.append(item.code) }
        if !item.credits.isEmpty, item.credits != "0" { parts.append("\(item.credits) tín chỉ") }
        if item.discount != 0 { parts.append("giảm \(VN.money(item.discount))") }
        if item.isRetake { parts.append("học lại") }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Chương trình đào tạo

struct ProgramsView: View {
    @Environment(AppModel.self) private var model
    @State private var selected = 0
    @State private var onlyMissing = false

    var body: some View {
        PortalScreen(title: "Chương trình", loader: model.study.programs,
                     page: PortalPage(title: "Chương trình đào tạo", path: "ctdt")) { programs, _ in
            if programs.count > 1 {
                Picker("Chương trình", selection: $selected) {
                    ForEach(programs) { Text($0.name).tag($0.id) }
                }
                .pickerStyle(.menu)
                .glassCard()
            }
            if let program = programs.first(where: { $0.id == selected }) ?? programs.first {
                let passed = program.courses.filter(\.isPassed).count
                VStack(alignment: .leading, spacing: 12) {
                    Text(program.name).font(.headline)
                    if passed > 0 {
                        ProgressView(value: Double(passed), total: Double(program.courses.count))
                        Text("Đã đạt \(passed)/\(program.courses.count) môn trong danh sách")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Toggle("Chỉ hiện môn chưa đạt", isOn: $onlyMissing)
                }
                .glassCard(tint: .purple)
                if program.courses.isEmpty { EmptyCard(icon: "list.bullet.rectangle", text: "Chưa có môn nào") }
                ForEach(program.semesters) { semester in
                    let courses = onlyMissing ? semester.courses.filter { !$0.isPassed } : semester.courses
                    if !courses.isEmpty { ProgramSemesterCard(name: semester.name, courses: courses) }
                }
            }
        }
    }
}

struct ProgramSemesterCard: View {
    let name: String
    let courses: [ProgramCourse]
    @State private var isOpen = false

    var body: some View {
        DisclosureGroup(isExpanded: $isOpen) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(courses) { course in
                    row(course)
                    if course.id != courses.last?.id { Divider() }
                }
            }
            .padding(.top, 8)
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(name).font(.headline).foregroundStyle(Color.primary)
                Text("\(courses.count) môn").font(.caption).foregroundStyle(.secondary)
            }
        }
        .glassCard()
    }

    private func row(_ course: ProgramCourse) -> some View {
        let status = course.isPassed ? "Đã đạt" : (course.isStudied ? "Đã học, chưa đạt" : "Chưa học")
        let icon = course.isPassed ? "checkmark.circle.fill" : (course.isStudied ? "exclamationmark.circle" : "circle")
        let color: Color = course.isPassed ? .green : (course.isStudied ? .orange : .secondary)
        let details = [course.code, course.credits.isEmpty ? "" : "\(course.credits) tín chỉ", course.isRequired ? "bắt buộc" : ""]
        return HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: icon).foregroundStyle(color).accessibilityLabel(status)
            VStack(alignment: .leading, spacing: 2) {
                Text(course.name).font(.subheadline)
                Text(details.filter { !$0.isEmpty }.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 8)
    }
}
