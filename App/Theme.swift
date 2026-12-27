import SwiftUI
import UIKit

/// Nền sáng hoặc đen. Chưa bấm đổi thì theo cài đặt của iPhone.
@MainActor
enum Theme {
    private static let key = "theme"

    /// nil khi theo cài đặt của iPhone.
    static var choice: String? { UserDefaults.standard.string(forKey: key) }

    static var style: UIUserInterfaceStyle {
        switch choice {
        case "light": return .light
        case "dark": return .dark
        default: return .unspecified
        }
    }

    /// Đổi nền; nền mới lan ra từ `view` như một giọt nước.
    static func toggle(from view: UIView?) {
        let windows = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }
        guard let window = view?.window ?? windows.first else { return }
        let next: UIUserInterfaceStyle = window.traitCollection.userInterfaceStyle == .dark ? .light : .dark
        // Trùng với cài đặt của iPhone thì thôi ghi nhớ, để lại tự đổi theo máy.
        let matchesPhone = window.windowScene?.traitCollection.userInterfaceStyle == next
        let choice: String? = matchesPhone ? nil : (next == .dark ? "dark" : "light")
        UserDefaults.standard.set(choice, forKey: key)

        let cover = UIAccessibility.isReduceMotionEnabled ? nil : window.snapshotView(afterScreenUpdates: false)
        if let cover { window.addSubview(cover) }
        window.overrideUserInterfaceStyle = style
        guard let cover else { return AppModel.shared.reloadWidgets() }
        cover.isUserInteractionEnabled = false

        let bounds = window.bounds
        var center = CGPoint(x: bounds.maxX - 36, y: 80)
        if let view { center = view.convert(CGPoint(x: view.bounds.midX, y: view.bounds.midY), to: window) }
        let far = hypot(max(center.x, bounds.width - center.x), max(center.y, bounds.height - center.y))

        // Ảnh chụp nền cũ, có một lỗ tròn lớn dần.
        func hole(_ radius: CGFloat) -> CGPath {
            let path = UIBezierPath(rect: bounds)
            path.append(UIBezierPath(arcCenter: center, radius: radius, startAngle: 0, endAngle: 2 * .pi, clockwise: true))
            return path.cgPath
        }
        let mask = CAShapeLayer()
        mask.fillRule = .evenOdd
        mask.path = hole(far)
        cover.layer.mask = mask
        let grow = CABasicAnimation(keyPath: "path")
        grow.fromValue = hole(1)
        grow.toValue = hole(far)
        grow.duration = 0.65
        grow.timingFunction = CAMediaTimingFunction(controlPoints: 0.4, 0, 0.2, 1)
        mask.add(grow, forKey: "grow")
        Task {
            try? await Task.sleep(for: .seconds(0.7))
            cover.removeFromSuperview()
            // Widget đổi nền theo. Chờ hiệu ứng xong mới ghi, để không bị khựng.
            AppModel.shared.reloadWidgets()
        }
    }
}

/// Áp dụng nền đã chọn ngay khi cửa sổ xuất hiện, trước lần vẽ đầu tiên.
struct ThemeHost: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView { HostView() }
    func updateUIView(_ uiView: UIView, context: Context) {}

    private final class HostView: UIView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            window?.overrideUserInterfaceStyle = Theme.style
        }
    }
}

/// Nút mặt trăng, mặt trời ở góc trên.
struct ThemeButton: View {
    @Environment(\.colorScheme) private var scheme
    @State private var anchor = ViewAnchor()
    @State private var taps = 0

    var body: some View {
        Button {
            taps += 1
            Theme.toggle(from: anchor.view)
        } label: {
            Image(systemName: scheme == .dark ? "sun.max.fill" : "moon.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 36, height: 36)
                .glass(Circle(), glint: true)
                .contentShape(Circle())
        }
        .buttonStyle(PressStyle())
        .background { AnchorView(anchor: anchor) }
        .sensoryFeedback(.impact(weight: .light), trigger: taps)
        .accessibilityLabel(scheme == .dark ? "Đổi sang nền sáng" : "Đổi sang nền đen")
    }
}

/// Cho biết nút đang nằm ở đâu trên màn hình, kể cả khi nút ở trong thanh tiêu đề.
private final class ViewAnchor {
    weak var view: UIView?
}

private struct AnchorView: UIViewRepresentable {
    let anchor: ViewAnchor

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        anchor.view = view
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) { anchor.view = uiView }
}
