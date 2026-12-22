import SwiftUI

// Liquid Glass của Apple cần iOS 26. Ở đây dựng lại vẻ ngoài đó cho iOS 18:
// nền loang màu phía sau, lớp kính mờ, vệt sáng ở góc và viền phản chiếu.

private struct GlassModifier<S: InsettableShape>: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let shape: S
    let tint: Color?

    func body(content: Content) -> some View {
        content
            .background { glass }
            .overlay { rim }
    }

    private var isDark: Bool { scheme == .dark }

    private var glass: some View {
        ZStack {
            if reduceTransparency {
                shape.fill(Color(.secondarySystemBackground))
            } else {
                shape.fill(.ultraThinMaterial)
                    .shadow(color: .black.opacity(isDark ? 0.35 : 0.12), radius: 14, y: 6)
            }
            if let tint {
                shape.fill(tint.opacity(isDark ? 0.20 : 0.14))
            }
            shape.fill(LinearGradient(
                stops: [
                    .init(color: .white.opacity(isDark ? 0.16 : 0.50), location: 0),
                    .init(color: .white.opacity(0), location: 0.45),
                    .init(color: .white.opacity(isDark ? 0.05 : 0.18), location: 1),
                ],
                startPoint: .topLeading, endPoint: .bottomTrailing))
        }
    }

    private var rim: some View {
        shape.strokeBorder(
            LinearGradient(
                colors: [
                    .white.opacity(isDark ? 0.55 : 0.95),
                    .white.opacity(isDark ? 0.08 : 0.25),
                    .white.opacity(isDark ? 0.30 : 0.70),
                ],
                startPoint: .topLeading, endPoint: .bottomTrailing),
            lineWidth: 1)
            .allowsHitTesting(false)
    }
}

extension View {
    func glass<S: InsettableShape>(_ shape: S, tint: Color? = nil) -> some View {
        modifier(GlassModifier(shape: shape, tint: tint))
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
            return [
                Color(red: 0.05, green: 0.08, blue: 0.20), Color(red: 0.08, green: 0.16, blue: 0.38), Color(red: 0.12, green: 0.08, blue: 0.30),
                Color(red: 0.04, green: 0.20, blue: 0.34), Color(red: 0.14, green: 0.12, blue: 0.40), Color(red: 0.30, green: 0.10, blue: 0.34),
                Color(red: 0.03, green: 0.10, blue: 0.20), Color(red: 0.05, green: 0.22, blue: 0.32), Color(red: 0.12, green: 0.07, blue: 0.24),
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
    @Namespace private var namespace

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases) { tab in
                button(tab)
            }
        }
        .padding(5)
        .glass(Capsule())
        .padding(.horizontal, 20)
        .padding(.bottom, 6)
        .animation(.spring(duration: 0.4, bounce: 0.25), value: selection)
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
            .background {
                if isSelected {
                    Capsule()
                        .fill(Color.accentColor.opacity(0.16))
                        .overlay { Capsule().strokeBorder(.white.opacity(0.5), lineWidth: 1) }
                        .matchedGeometryEffect(id: "lens", in: namespace)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Khung chung: nền loang màu, tiêu đề lớn, kéo xuống để cập nhật.
struct GlassPage<Content: View>: View {
    let title: String
    let isLoading: Bool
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
            ToolbarItem(placement: .topBarTrailing) {
                if isLoading { ProgressView() }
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
            GlassPage(title: title, isLoading: model.isRefreshing, refresh: { await model.refresh() }) {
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
