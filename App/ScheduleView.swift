import SwiftUI

/// Cách xem lịch: một tuần, một tháng hoặc cả năm.
enum ScheduleScope: String, CaseIterable, Identifiable {
    case week, month, year

    private static let key = "scheduleScope"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .week: return "Tuần"
        case .month: return "Tháng"
        case .year: return "Năm"
        }
    }

    static var saved: ScheduleScope {
        ScheduleScope(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .week
    }

    func save() { UserDefaults.standard.set(rawValue, forKey: Self.key) }
}

struct ScheduleView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @State private var selectedDay = VN.calendar.startOfDay(for: Date())
    @State private var scope = ScheduleScope.saved
    /// true khi ngày vừa chọn nằm lệch theo chiều dọc nhiều hơn chiều ngang.
    @State private var movesDown = false

    private var today: Date { VN.calendar.startOfDay(for: Date()) }
    private var year: Int { VN.year(selectedDay) }

    /// Đổi mỗi khi có thể cần tải thêm học kỳ khác. Số đầu là năm cần tải, 0 là không cần.
    private var need: [Int] {
        let isNear = scope == .week && abs(VN.daysBetween(today, selectedDay)) <= 38
        let isReady = model.snapshot != nil && !model.needsLogin
        return [isNear ? 0 : year, isReady ? 1 : 0, model.failedYears.contains(year) ? 1 : 0]
    }

    var body: some View {
        let plan = SchedulePlan(snapshot: model.snapshot, archive: model.archive)
        GlassScreen(title: "Lịch học") {
            calendarCard(plan)
            if scope == .year {
                SectionTitle(text: "Năm \(String(year))")
                yearTotals(plan)
            } else {
                dayList(plan)
            }
        }
        .sensoryFeedback(.selection, trigger: selectedDay)
        .sensoryFeedback(.selection, trigger: scope)
        .onChange(of: need, initial: true) { _, need in
            if need[0] != 0 { Task { await model.loadYear(need[0]) } }
        }
    }

    // MARK: Khung lịch

    private func calendarCard(_ plan: SchedulePlan) -> some View {
        VStack(spacing: 14) {
            scopePicker
            header
            ZStack(alignment: .top) { grid(plan) }
            if model.loadingYears.contains(year) {
                Text("Đang tải lịch năm \(String(year))…").font(.subheadline).foregroundStyle(.secondary)
            } else if model.failedYears.contains(year) {
                HStack(spacing: 6) {
                    Text("Chưa tải được đủ lịch năm \(String(year)).").foregroundStyle(.secondary)
                    Button("Thử lại") { Task { await model.loadYear(year, again: true) } }.fontWeight(.semibold)
                }
                .font(.subheadline)
            }
        }
        .glassCard()
        .overlay { RunningBorder(cornerRadius: 24) }
    }

    private var scopePicker: some View {
        HStack(spacing: 0) {
            ForEach(ScheduleScope.allCases) { item in
                Button { show(item) } label: {
                    Text(item.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(item == scope ? Color.accentColor.onGlass(scheme) : Color.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .contentShape(Capsule())
                }
                .buttonStyle(PressStyle())
                .accessibilityAddTraits(item == scope ? .isSelected : [])
            }
        }
        .background { SlidingDrop(index: ScheduleScope.allCases.firstIndex(of: scope) ?? 0, count: ScheduleScope.allCases.count) }
        .padding(3)
        .background {
            Capsule().fill(Color.primary.opacity(0.06))
                .overlay { Capsule().strokeBorder(.white.opacity(0.22), lineWidth: 1) }
        }
    }

    private var header: some View {
        HStack {
            stepButton("chevron.left", label: "\(scope.title) trước", count: -1)
            Spacer()
            Button { select(today) } label: {
                VStack(spacing: 1) {
                    Text(rangeText).font(.headline.monospacedDigit()).contentTransition(.numericText())
                    Text("Về hôm nay").font(.caption).foregroundStyle(Color.accentColor)
                }
            }
            .buttonStyle(.plain)
            Spacer()
            stepButton("chevron.right", label: "\(scope.title) sau", count: 1)
        }
    }

    private var rangeText: String {
        switch scope {
        case .week:
            let start = VN.startOfWeek(selectedDay)
            return "\(VN.format(start, "dd/MM")) – \(VN.format(VN.addDays(6, to: start), "dd/MM"))"
        case .month: return "Tháng \(VN.month(selectedDay)), \(String(year))"
        case .year: return String(year)
        }
    }

    private func stepButton(_ icon: String, label: String, count: Int) -> some View {
        Button {
            switch scope {
            case .week: select(VN.addDays(7 * count, to: selectedDay))
            case .month: select(VN.addMonths(count, to: selectedDay))
            case .year: select(VN.addMonths(12 * count, to: selectedDay))
            }
        } label: {
            Image(systemName: icon)
                .font(.body.weight(.semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 40, height: 40)
                .glass(Circle(), glint: true)
                .contentShape(Circle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
    }

    @ViewBuilder
    private func grid(_ plan: SchedulePlan) -> some View {
        switch scope {
        case .week:
            let start = VN.startOfWeek(selectedDay)
            days((0..<7).map { VN.addDays($0, to: start) }, plan: plan, isWeek: true)
                .transition(bloom)
        case .month:
            VStack(spacing: 4) {
                HStack(spacing: 4) {
                    ForEach(["T2", "T3", "T4", "T5", "T6", "T7", "CN"], id: \.self) { name in
                        Text(name).font(.caption2.weight(.medium)).foregroundStyle(.secondary).frame(maxWidth: .infinity)
                    }
                }
                .accessibilityHidden(true)
                days(SchedulePlan.monthCells(selectedDay), plan: plan, isWeek: false)
            }
            .id(VN.startOfMonth(selectedDay))
            .transition(bloom)
        case .year:
            VStack(spacing: 14) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 3), spacing: 14) {
                    ForEach(months, id: \.self) { month in
                        MiniMonth(first: month, today: today, plan: plan) { open(month) }
                    }
                }
                HStack(spacing: 18) {
                    legend("Ngày học", color: .accentColor)
                    legend("Ngày thi", color: .orange)
                }
            }
            .id(year)
            .transition(bloom)
        }
    }

    private func days(_ cells: [Date?], plan: SchedulePlan, isWeek: Bool) -> some View {
        DayGrid(cells: cells, selectedDay: selectedDay, today: today, plan: plan, isWeek: isWeek,
                movesDown: movesDown, select: select)
    }

    private var months: [Date] {
        let first = VN.addMonths(1 - VN.month(selectedDay), to: VN.startOfMonth(selectedDay))
        return (0..<12).map { VN.addMonths($0, to: first) }
    }

    /// Nở ra như giọt nước vừa rơi xuống.
    private var bloom: AnyTransition {
        .asymmetric(insertion: .scale(scale: 0.94).combined(with: .opacity), removal: .opacity)
    }

    private func legend(_ text: String, color: Color) -> some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(text).font(.caption).foregroundStyle(.secondary)
        }
    }

    // MARK: Bên dưới khung lịch

    @ViewBuilder
    private func dayList(_ plan: SchedulePlan) -> some View {
        let now = Date()
        let classes = plan.classes(on: selectedDay)
        let exams = plan.exams(on: selectedDay)
        SectionTitle(text: "\(VN.weekday(selectedDay)), \(VN.format(selectedDay, "dd/MM/yyyy"))")
        if classes.isEmpty && exams.isEmpty {
            EmptyCard(icon: model.snapshot == nil ? "arrow.down.circle" : "cup.and.saucer", text: emptyText)
        }
        ForEach(exams) { ExamCard(exam: $0, now: now) }
        ForEach(classes) { ClassCard(item: $0, now: now) }
    }

    private var emptyText: String {
        if model.snapshot != nil { return "Không có lịch học" }
        return model.isRefreshing ? "Đang tải lịch…" : "Chưa có dữ liệu. Kéo xuống để tải."
    }

    private func yearTotals(_ plan: SchedulePlan) -> some View {
        let totals = plan.totals(in: year)
        return HStack(alignment: .top) {
            StatTile(title: "Buổi học", value: "\(totals.sessions)", color: .blue)
            StatTile(title: "Ngày học", value: "\(totals.days)", color: .blue)
            StatTile(title: "Môn thi", value: "\(totals.exams)", color: .orange)
        }
        .glassCard()
    }

    // MARK: Thao tác

    private func select(_ day: Date) {
        let across = abs(VN.weekdayIndex(day) - VN.weekdayIndex(selectedDay))
        let isSameMonth = VN.startOfMonth(day) == VN.startOfMonth(selectedDay)
        let down = scope == .month && isSameMonth ? abs(VN.dayOfMonth(day) - VN.dayOfMonth(selectedDay)) / 7 : 0
        movesDown = down > across
        withAnimation(.spring(duration: 0.5, bounce: 0.22)) { selectedDay = day }
    }

    private func show(_ next: ScheduleScope) {
        next.save()
        withAnimation(.spring(duration: 0.5, bounce: 0.18)) { scope = next }
    }

    /// Mở một tháng từ màn hình năm: ưu tiên hôm nay, rồi ngày đang chọn, rồi mùng 1.
    private func open(_ month: Date) {
        let day = [today, selectedDay].first { VN.startOfMonth($0) == month } ?? month
        ScheduleScope.month.save()
        withAnimation(.spring(duration: 0.5, bounce: 0.18)) {
            selectedDay = day
            scope = .month
        }
    }
}

// MARK: - Các ô ngày

/// Lưới 7 cột, có một giọt nước xanh trượt tới ngày đang chọn.
private struct DayGrid: View {
    let cells: [Date?]
    let selectedDay: Date
    let today: Date
    let plan: SchedulePlan
    let isWeek: Bool
    let movesDown: Bool
    let select: (Date) -> Void

    private var rows: Int { cells.count / 7 }

    var body: some View {
        VStack(spacing: 4) {
            ForEach(0..<rows, id: \.self) { row in
                HStack(spacing: 4) {
                    ForEach(0..<7, id: \.self) { column in cell(cells[row * 7 + column]) }
                }
            }
        }
        .background { drop }
    }

    @ViewBuilder
    private func cell(_ day: Date?) -> some View {
        if let day {
            DayCell(day: day, isSelected: day == selectedDay, isToday: day == today,
                    hasClass: plan.classDays.contains(day), hasExam: plan.examDays.contains(day),
                    isWeek: isWeek) { select(day) }
        } else {
            Color.clear.frame(maxWidth: .infinity).frame(height: DayCell.height)
        }
    }

    @ViewBuilder
    private var drop: some View {
        if let index = cells.firstIndex(where: { $0 == selectedDay }) {
            GeometryReader { box in
                let width = (box.size.width - 24) / 7
                let height = (box.size.height - 4 * CGFloat(rows - 1)) / CGFloat(rows)
                WaterDrop(shape: RoundedRectangle(cornerRadius: 15, style: .continuous),
                          tint: .accentColor, fill: 0.92, glint: 0.5)
                    .wobble(trigger: selectedDay, upright: movesDown)
                    .frame(width: width, height: height)
                    .offset(x: CGFloat(index % 7) * (width + 4), y: CGFloat(index / 7) * (height + 4))
            }
        }
    }
}

private struct DayCell: View {
    /// Chiều cao một ô khi xem tháng.
    static let height: CGFloat = 44

    let day: Date
    let isSelected: Bool
    let isToday: Bool
    let hasClass: Bool
    let hasExam: Bool
    let isWeek: Bool
    let action: () -> Void

    private var color: Color { isSelected ? .white : (isToday ? .accentColor : .primary) }

    var body: some View {
        Button(action: action) {
            VStack(spacing: isWeek ? 4 : 3) {
                if isWeek { Text(VN.shortWeekday(day)).font(.caption2.weight(.medium)) }
                Text("\(VN.dayOfMonth(day))")
                    .font(.body.weight(isToday || isSelected ? .bold : .regular).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                HStack(spacing: 3) {
                    if hasClass { dot(isSelected ? .white : .accentColor) }
                    if hasExam { dot(.orange) }
                }
                .frame(height: 5)
            }
            .foregroundStyle(color)
            .frame(maxWidth: .infinity)
            .frame(height: isWeek ? nil : Self.height)
            .padding(.vertical, isWeek ? 8 : 0)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var label: String {
        "\(VN.weekday(day)) \(VN.format(day, "dd/MM"))" + (hasClass ? ", có lịch học" : "") + (hasExam ? ", có lịch thi" : "")
    }

    private func dot(_ color: Color) -> some View {
        Circle().fill(color).frame(width: 5, height: 5)
    }
}

/// Một tháng thu nhỏ trong màn hình năm: mỗi ngày một chấm.
private struct MiniMonth: View {
    let first: Date
    let today: Date
    let plan: SchedulePlan
    let open: () -> Void

    var body: some View {
        let days = SchedulePlan.monthCells(first).map { day in
            (day: day, isExam: day.map { plan.examDays.contains($0) } ?? false,
             isClass: day.map { plan.classDays.contains($0) } ?? false)
        }
        let isNow = VN.startOfMonth(today) == first
        let classCount = days.filter { $0.isClass }.count
        let examCount = days.filter { $0.isExam }.count
        Button(action: open) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Tháng \(VN.month(first))")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(isNow ? Color.accentColor : Color.primary)
                Canvas { context, size in
                    let gap: CGFloat = 3
                    let side = (size.width - 6 * gap) / 7
                    for (index, item) in days.enumerated() {
                        guard let day = item.day else { continue }
                        let spot = CGRect(x: CGFloat(index % 7) * (side + gap), y: CGFloat(index / 7) * (side + gap),
                                          width: side, height: side)
                        let color: Color = item.isExam ? .orange : (item.isClass ? .accentColor : .primary.opacity(0.10))
                        context.fill(Path(ellipseIn: spot), with: .color(color))
                        if day == today {
                            context.stroke(Path(ellipseIn: spot.insetBy(dx: 0.75, dy: 0.75)), with: .color(.primary), lineWidth: 1.5)
                        }
                    }
                }
                // Đủ chỗ cho 6 hàng, để các tháng thẳng hàng với nhau.
                .aspectRatio(7.0 / 6.0, contentMode: .fit)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("Tháng \(VN.month(first)), \(classCount) ngày học" + (examCount > 0 ? ", \(examCount) ngày thi" : ""))
    }
}
