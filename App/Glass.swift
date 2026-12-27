import SwiftUI

// Liquid Glass của Apple cần iOS 26. Ở đây dựng lại vẻ ngoài đó cho iOS 18:
// nền loang màu phía sau, lớp kính mờ, vệt sáng ở góc và viền ánh màu như bong bóng nước.

private struct GlassModifier<S: InsettableShape>: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let shape: S
    let tint: Color?
    /// Thêm đốm sáng, dành cho các giọt nhỏ.
    let glint: Bool
    /// Luôn làm mờ phần nằm dưới, dành cho thanh nổi trên nội dung.
    let blurs: Bool

    func body(content: Content) -> some View {
        content
            .background { glass }
            .overlay { SoapRim(shape: shape) }
            .overlay { if glint { Glint().opacity(isDark ? 0.85 : 1).clipShape(shape) } }
    }

    private var isDark: Bool { scheme == .dark }

    private var glass: some View {
        ZStack {
            if reduceTransparency {
                shape.fill(Color(.secondarySystemBackground))
            } else if isDark && !blurs {
                // Trên nền đen, kính mờ của iOS thành màu xám; để gần trong suốt thì mới ra giọt nước.
                shape.fill(Color(red: 0.59, green: 0.69, blue: 1).opacity(0.06))
            } else {
                shape.fill(.ultraThinMaterial)
                    .shadow(color: .black.opacity(isDark ? 0.45 : 0.12), radius: 14, y: 6)
            }
            if let tint {
                shape.fill(tint.opacity(isDark ? 0.20 : 0.14))
            }
            shape.fill(LinearGradient(
                stops: [
                    .init(color: .white.opacity(isDark ? 0.13 : 0.50), location: 0),
                    .init(color: .white.opacity(0), location: 0.45),
                    .init(color: .white.opacity(isDark ? 0.05 : 0.18), location: 1),
                ],
                startPoint: .topLeading, endPoint: .bottomTrailing))
            // Mặt trên cong nên bắt sáng, mép xa đọng ánh xanh.
            shape.fill(EllipticalGradient(
                colors: [.white.opacity(isDark ? 0.13 : 0.55), .white.opacity(0)],
                center: UnitPoint(x: 0.1, y: -0.16), startRadiusFraction: 0, endRadiusFraction: 0.6))
            shape.fill(EllipticalGradient(
                colors: [far, far.opacity(0)],
                center: UnitPoint(x: 1.05, y: 1.15), startRadiusFraction: 0, endRadiusFraction: 0.5))
        }
    }

    private var far: Color {
        isDark ? Color(red: 0.41, green: 0.65, blue: 1).opacity(0.22) : .white.opacity(0.55)
    }
}

extension View {
    func glass<S: InsettableShape>(_ shape: S, tint: Color? = nil, glint: Bool = false, blurs: Bool = false) -> some View {
        modifier(GlassModifier(shape: shape, tint: tint, glint: glint, blurs: blurs))
    }

    func glassCard(tint: Color? = nil) -> some View {
        padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glass(RoundedRectangle(cornerRadius: 24, style: .continuous), tint: tint)
    }
}

/// Nền loang màu: kính chỉ thấy rõ khi có màu phía sau.
struct GlassBackdrop: View {
    @Environment(\.colorScheme) private var scheme

    private var colors: [Color] {
        if scheme == .dark {
            // Nền đen, chỉ ửng màu rất nhẹ ở giữa để thấy được kính.
            return [
                .black, .black, .black,
                Color(red: 0.015, green: 0.11, blue: 0.20), Color(red: 0.085, green: 0.07, blue: 0.28), Color(red: 0.20, green: 0.05, blue: 0.23),
                Color(red: 0.005, green: 0.02, blue: 0.05), Color(red: 0.015, green: 0.09, blue: 0.14), Color(red: 0.05, green: 0.02, blue: 0.10),
            ]
        }
        return [
            Color(red: 0.80, green: 0.91, blue: 1.00), Color(red: 0.72, green: 0.84, blue: 1.00), Color(red: 0.88, green: 0.84, blue: 1.00),
            Color(red: 0.76, green: 0.95, blue: 0.97), Color(red: 0.86, green: 0.88, blue: 1.00), Color(red: 1.00, green: 0.85, blue: 0.93),
            Color(red: 0.92, green: 0.97, blue: 1.00), Color(red: 0.80, green: 0.93, blue: 0.98), Color(red: 0.93, green: 0.88, blue: 1.00),
        ]
    }

    var body: some View {
        MeshGradient(
            width: 3, height: 3,
            points: [
                [0.0, 0.0], [0.5, 0.0], [1.0, 0.0],
                [0.0, 0.45], [0.6, 0.4], [1.0, 0.55],
                [0.0, 1.0], [0.45, 1.0], [1.0, 1.0],
            ],
            colors: colors)
            .ignoresSafeArea()
    }
}

/// Nút kính hơi lún xuống khi nhấn.
struct GlassButtonStyle: ButtonStyle {
    var tint: Color?
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(tint ?? Color.primary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .glass(Capsule(), tint: tint)
            .contentShape(Capsule())
            .opacity(isEnabled ? 1 : 0.5)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(duration: 0.25, bounce: 0.4), value: configuration.isPressed)
    }
}

// MARK: Khung màn hình và thanh tab nổi

enum AppTab: String, CaseIterable, Identifiable {
    case schedule, exams, study, account

    var id: String { rawValue }

    var title: String {
        switch self {
        case .schedule: return "Lịch học"
        case .exams: return "Lịch thi"
        case .study: return "Học vụ"
        case .account: return "Tài khoản"
        }
    }

    var icon: String {
        switch self {
        case .schedule: return "calendar"
        case .exams: return "pencil.and.list.clipboard"
        case .study: return "square.grid.2x2"
        case .account: return "person.crop.circle"
        }
    }
}

struct GlassTabBar: View {
    @Binding var selection: AppTab

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases) { tab in
                button(tab)
            }
        }
        .background { SlidingDrop(index: AppTab.allCases.firstIndex(of: selection) ?? 0, count: AppTab.allCases.count) }
        .padding(5)
        .glass(Capsule(), blurs: true)
        .padding(.horizontal, 20)
        .padding(.bottom, 6)
        .animation(.easeOut(duration: 0.25), value: selection)
        .sensoryFeedback(.selection, trigger: selection)
    }

    private func button(_ tab: AppTab) -> some View {
        let isSelected = tab == selection
        return Button {
            selection = tab
        } label: {
            VStack(spacing: 3) {
                Image(systemName: tab.icon).font(.system(size: 19, weight: .medium))
                Text(tab.title).font(.caption2.weight(.semibold))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .foregroundStyle(isSelected ? Color.accentColor : Color.primary)
            .contentShape(Capsule())
        }
        .buttonStyle(PressStyle())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Khung chung: nền loang màu, tiêu đề lớn, kéo xuống để cập nhật.
struct GlassPage<Content: View>: View {
    let title: String
    let isLoading: Bool
    /// Màn hình đầu của mỗi tab có nút đổi nền.
    var showsTheme = false
    let refresh: @MainActor () async -> Void
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) { content }
                .padding(.horizontal, 16)
                .padding(.top, 4)
        }
        // Chừa chỗ cho thanh tab nổi.
        .contentMargins(.bottom, 96, for: .scrollContent)
        .scrollDismissesKeyboard(.immediately)
        // Chạy trong Task riêng để việc vẽ lại màn hình không huỷ lượt tải.
        .refreshable { await Task { await refresh() }.value }
        .background { GlassBackdrop() }
        .navigationTitle(title)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if isLoading { ProgressView() }
                if showsTheme { ThemeButton() }
            }
        }
        .toolbar(.hidden, for: .tabBar)
    }
}

/// Màn hình gốc của các tab lịch và tài khoản: kéo xuống là tải lại lịch.
struct GlassScreen<Content: View>: View {
    @Environment(AppModel.self) private var model
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        NavigationStack {
            GlassPage(title: title, isLoading: model.isRefreshing, showsTheme: true, refresh: { await model.refresh() }) {
                StatusCard()
                content
            }
        }
    }
}

struct SectionTitle: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.headline)
            .padding(.top, 6)
            .padding(.leading, 4)
            .accessibilityAddTraits(.isHeader)
    }
}

struct EmptyCard: View {
    let icon: String
    let text: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.largeTitle).foregroundStyle(.secondary)
            Text(text).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .glassCard()
    }
}
