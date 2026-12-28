import SwiftUI

// Cách vẽ kính và giọt nước, dùng chung cho ứng dụng và widget.

extension Color {
    /// Dành cho chữ màu nằm trên giọt nước: nền đen thì sáng lên, nền sáng thì đậm hơn một chút, để không bị chìm.
    func onGlass(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? mix(with: .white, by: 0.5) : mix(with: .black, by: 0.12)
    }
}

/// Đốm sáng trên một giọt nhỏ, kèm vệt phản chiếu mờ ở phía đối diện.
struct Glint: View {
    var body: some View {
        GeometryReader { box in
            spot(strength: 1)
                .frame(width: box.size.width * 0.42, height: box.size.height * 0.24)
                .position(x: box.size.width * 0.31, y: box.size.height * 0.17)
            spot(strength: 0.6)
                .frame(width: box.size.width * 0.54, height: box.size.height * 0.16)
                .position(x: box.size.width * 0.67, y: box.size.height * 0.91)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func spot(strength: Double) -> some View {
        EllipticalGradient(
            stops: [
                .init(color: .white.opacity(strength), location: 0),
                .init(color: .white.opacity(strength * 0.55), location: 0.45),
                .init(color: .white.opacity(0), location: 1),
            ],
            center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
    }
}

/// Viền sáng ánh màu: trắng ở chỗ ánh sáng chiếu vào, xanh và hồng nhạt ở giữa, trắng lại ở mép xa.
struct SoapRim<S: InsettableShape>: View {
    @Environment(\.colorScheme) private var scheme
    let shape: S

    var body: some View {
        let isDark = scheme == .dark
        shape.strokeBorder(
            LinearGradient(
                stops: [
                    .init(color: .white.opacity(isDark ? 0.72 : 0.95), location: 0),
                    .init(color: Color(red: 0.59, green: 0.88, blue: 1).opacity(isDark ? 0.20 : 0.25), location: 0.36),
                    .init(color: Color(red: 0.92, green: 0.69, blue: 1).opacity(isDark ? 0.20 : 0.25), location: 0.68),
                    .init(color: .white.opacity(isDark ? 0.50 : 0.70), location: 1),
                ],
                startPoint: .topLeading, endPoint: .bottomTrailing),
            lineWidth: 1)
            .allowsHitTesting(false)
    }
}

/// Giọt nước nằm dưới mục đang chọn.
struct WaterDrop<S: InsettableShape>: View {
    @Environment(\.colorScheme) private var scheme
    let shape: S
    let tint: Color
    /// 0 là trong suốt, 1 là đặc màu.
    let fill: Double
    var glint = 1.0

    var body: some View {
        let isDark = scheme == .dark
        ZStack {
            shape.fill(tint.opacity(fill))
                .shadow(color: tint.opacity(fill * 0.38), radius: 6, y: 3)
            shape.fill(EllipticalGradient(
                colors: [.white.opacity(isDark ? 0.30 : 0.55), .white.opacity(0)],
                center: UnitPoint(x: 0.1, y: -0.16), startRadiusFraction: 0, endRadiusFraction: 0.6))
            // Ánh sáng đi qua giọt nước rồi đọng lại ở mép xa.
            shape.strokeBorder(
                LinearGradient(
                    colors: [.white.opacity(0), Color(red: 0.59, green: 0.84, blue: 1).opacity(0.85)],
                    startPoint: .center, endPoint: .bottomTrailing),
                lineWidth: 5)
                .blur(radius: 4)
                .clipShape(shape)
            SoapRim(shape: shape)
            Glint().opacity(glint).clipShape(shape)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Phần sáng của tấm kính: màu phủ, vệt sáng ở góc và ánh xanh đọng ở mép xa.
struct GlassShine<S: InsettableShape>: View {
    @Environment(\.colorScheme) private var scheme
    let shape: S
    let tint: Color?

    private var isDark: Bool { scheme == .dark }

    var body: some View {
        ZStack {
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
