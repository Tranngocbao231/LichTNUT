import SwiftUI
import UIKit

// Cách giọt nước di chuyển và rung. Phần vẽ giọt nước nằm trong SharedUI/WaterLook.swift, dùng chung với widget.

/// Giọt nước trượt tới mục đang chọn, trong một hàng gồm các mục rộng bằng nhau.
struct SlidingDrop: View {
    let index: Int
    let count: Int

    var body: some View {
        GeometryReader { box in
            let width = box.size.width / CGFloat(count)
            WaterDrop(shape: Capsule(), tint: .accentColor, fill: 0.16)
                .wobble(trigger: index)
                .frame(width: width)
                .offset(x: width * CGFloat(index))
                .animation(.spring(duration: 0.5, bounce: 0.25), value: index)
        }
    }
}

// MARK: Rung như nước

private struct Squash {
    var along: CGFloat = 1
    var across: CGFloat = 1
}

/// Đang chạy thì dài và mảnh, tới nơi thì tròn lại và rung nhẹ.
private struct Wobble<Trigger: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let trigger: Trigger
    let upright: Bool

    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            content.keyframeAnimator(initialValue: Squash(), trigger: trigger) { [upright] view, value in
                view.scaleEffect(x: upright ? value.across : value.along, y: upright ? value.along : value.across)
            } keyframes: { _ in
                KeyframeTrack(\.along) {
                    CubicKeyframe(1.26, duration: 0.17)
                    CubicKeyframe(0.92, duration: 0.18)
                    CubicKeyframe(1.035, duration: 0.15)
                    CubicKeyframe(1, duration: 0.14)
                }
                KeyframeTrack(\.across) {
                    CubicKeyframe(0.86, duration: 0.17)
                    CubicKeyframe(1.09, duration: 0.18)
                    CubicKeyframe(0.975, duration: 0.15)
                    CubicKeyframe(1, duration: 0.14)
                }
            }
        }
    }
}

extension View {
    /// `upright` là true khi giọt nước đi theo chiều dọc.
    func wobble<Trigger: Equatable>(trigger: Trigger, upright: Bool = false) -> some View {
        modifier(Wobble(trigger: trigger, upright: upright))
    }
}

/// Hơi lún xuống khi nhấn rồi nảy lại.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.spring(duration: 0.3, bounce: 0.45), value: configuration.isPressed)
    }
}

// MARK: Viền chạy

/// Vệt sáng chạy quanh khung lịch, một vòng 4 giây, theo chiều kim đồng hồ.
struct RunningBorder: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let cornerRadius: CGFloat

    var body: some View {
        if !reduceMotion {
            RunningBorderLayer(cornerRadius: cornerRadius, isDark: scheme == .dark)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

private struct RunningBorderLayer: UIViewRepresentable {
    let cornerRadius: CGFloat
    let isDark: Bool

    func makeUIView(context: Context) -> RunningBorderView { RunningBorderView(cornerRadius: cornerRadius) }
    func updateUIView(_ uiView: RunningBorderView, context: Context) { uiView.isDark = isDark }
}

/// Dùng Core Animation để hệ thống tự chạy hiệu ứng, ứng dụng không phải vẽ lại từng khung hình.
/// Nhiều nét cùng đầu, dài ngắn khác nhau, chồng lên nhau thành cái đuôi mờ dần.
final class RunningBorderView: UIView {
    private static let strandCount = 30
    /// Độ dài vệt sáng so với cả vòng.
    private static let tail = 0.27

    private let cornerRadius: CGFloat
    private var strands: [CAShapeLayer] = []
    private var drawnSize = CGSize.zero

    var isDark = false {
        didSet { if isDark != oldValue { paint() } }
    }

    init(cornerRadius: CGFloat) {
        self.cornerRadius = cornerRadius
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        for _ in 0..<Self.strandCount {
            let strand = CAShapeLayer()
            strand.fillColor = nil
            strand.lineWidth = 2
            strand.lineCap = .round
            // Chưa chạy thì không hiện gì.
            strand.strokeStart = 0
            strand.strokeEnd = 0
            layer.addSublayer(strand)
            strands.append(strand)
        }
        paint()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Không dùng") }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { run() }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.size != drawnSize, bounds.width > 4, bounds.height > 4 else { return }
        drawnSize = bounds.size
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).inset(by: 1)
        let outline = Self.clockwise(shape.path(in: bounds).cgPath)
        // Hai vòng liền nhau, để vệt sáng đi qua điểm đầu mà không bị đứt.
        let laps = CGMutablePath()
        laps.addPath(outline)
        laps.addPath(outline)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for strand in strands { strand.path = laps }
        CATransaction.commit()
    }

    private func run() {
        guard strands.first?.animation(forKey: "run") == nil else { return }
        for (index, strand) in strands.enumerated() {
            let length = Self.tail * (1 - Double(index) / Double(strands.count)) + 0.004
            let start = CABasicAnimation(keyPath: "strokeStart")
            start.fromValue = (1 - length) / 2
            start.toValue = (2 - length) / 2
            let end = CABasicAnimation(keyPath: "strokeEnd")
            end.fromValue = 0.5
            end.toValue = 1.0
            let lap = CAAnimationGroup()
            lap.animations = [start, end]
            lap.duration = 4
            lap.repeatCount = .infinity
            // Giữ lại khi ứng dụng xuống nền rồi mở lên.
            lap.isRemovedOnCompletion = false
            strand.add(lap, forKey: "run")
        }
    }

    private func paint() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        var covered = 0.0
        for (index, strand) in strands.enumerated() {
            let part = Double(index + 1) / Double(strands.count)
            let target = min(1, pow(part / 0.76, 0.9))
            let alpha = covered < 1 ? 1 - (1 - target) / (1 - covered) : 1
            covered = target
            strand.strokeColor = color(at: part).withAlphaComponent(CGFloat(alpha)).cgColor
        }
        CATransaction.commit()
    }

    /// Từ đuôi (0) tới đầu (1): tím, xanh, rồi sáng dần.
    private func color(at part: Double) -> UIColor {
        let tail: [Double] = isDark ? [130, 90, 255] : [120, 90, 255]
        let body: [Double] = isDark ? [46, 150, 255] : [0, 108, 255]
        let head: [Double] = isDark ? [236, 248, 255] : [60, 190, 255]
        if part < 0.44 { return Self.mix(tail, body, part / 0.44) }
        if part < 0.76 { return Self.mix(body, body, 0) }
        return Self.mix(body, head, min(1, (part - 0.76) / 0.17))
    }

    private static func mix(_ from: [Double], _ to: [Double], _ amount: Double) -> UIColor {
        func channel(_ index: Int) -> CGFloat { CGFloat((from[index] + (to[index] - from[index]) * amount) / 255) }
        return UIColor(red: channel(0), green: channel(1), blue: channel(2), alpha: 1)
    }

    /// Đường viền có thể được vẽ theo chiều nào tuỳ phiên bản iOS, nên kiểm tra rồi đảo lại nếu cần.
    private static func clockwise(_ path: CGPath) -> CGPath {
        var points: [CGPoint] = []
        path.applyWithBlock { element in
            let item = element.pointee
            switch item.type {
            case .moveToPoint, .addLineToPoint: points.append(item.points[0])
            case .addQuadCurveToPoint: points.append(item.points[1])
            case .addCurveToPoint: points.append(item.points[2])
            default: break
            }
        }
        var area: CGFloat = 0
        for (one, two) in zip(points, points.dropFirst()) { area += one.x * two.y - two.x * one.y }
        return area >= 0 ? path : UIBezierPath(cgPath: path).reversing().cgPath
    }
}
