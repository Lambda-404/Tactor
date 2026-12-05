import SwiftUI
import UIKit

// MARK: - Apple Creator Studio + Liquid Glass Palette & Typography

enum HardwarePalette {
    static let chassis = Color.black                                         // #000000
    static let recessed = Color(red: 0.110, green: 0.110, blue: 0.118)       // #1C1C1E
    static let surface = Color(red: 0.086, green: 0.086, blue: 0.094)        // #161618
    static let drawer = Color(red: 0.110, green: 0.110, blue: 0.118)         // #1C1C1E
    static let keycapTop = Color(red: 0.173, green: 0.173, blue: 0.180)      // #2C2C2E
    static let keycapBottom = Color(red: 0.173, green: 0.173, blue: 0.180)   // #2C2C2E
    static let hairline = Color.white.opacity(0.10)
    static let topBevel = Color.white.opacity(0.14)

    static let cyan = Color(red: 0.039, green: 0.518, blue: 1.0)             // #0A84FF Apple Pro Blue
    static let amber = Color(red: 1.0, green: 0.624, blue: 0.039)            // #FF9F0A Studio Amber
    static let green = Color(red: 0.188, green: 0.820, blue: 0.345)          // #30D158 Live Green
    static let danger = Color(red: 1.0, green: 0.271, blue: 0.227)           // #FF453A

    static let uiCyan = UIColor(red: 0.039, green: 0.518, blue: 1.0, alpha: 1)
    static let uiAmber = UIColor(red: 1.0, green: 0.624, blue: 0.039, alpha: 1)
}

// MARK: - Native Liquid Glass Helpers (iPadOS 26+ with UltraThin Material Fallback)

struct LiquidGlassGroup<Content: View>: View {
    let spacing: CGFloat
    @ViewBuilder let content: Content

    init(spacing: CGFloat = 10, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    var body: some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content
            }
        } else {
            content
        }
    }
}

extension View {
    @ViewBuilder
    func liquidGlass<S: Shape>(
        in shape: S,
        tint: Color? = nil,
        interactive: Bool = false
    ) -> some View {
        if #available(iOS 26.0, *) {
            switch (tint, interactive) {
            case (let tint?, true):
                self.glassEffect(.regular.tint(tint).interactive(), in: shape)
            case (let tint?, false):
                self.glassEffect(.regular.tint(tint), in: shape)
            case (nil, true):
                self.glassEffect(.regular.interactive(), in: shape)
            case (nil, false):
                self.glassEffect(.regular, in: shape)
            }
        } else {
            self
                .background {
                    shape
                        .fill(.ultraThinMaterial)
                        .overlay {
                            if let tint {
                                shape.fill(tint.opacity(0.24))
                            }
                        }
                        .overlay(
                            shape.stroke(Color.white.opacity(0.14), lineWidth: 1)
                        )
                }
        }
    }
}

struct SilkscreenText: View {
    let title: String
    var color: Color = .white.opacity(0.62)
    var size: CGFloat = 11

    init(_ title: String, color: Color = .white.opacity(0.62), size: CGFloat = 11) {
        self.title = title
        self.color = color
        self.size = size
    }

    var body: some View {
        Text(title)
            .font(.system(size: size, weight: .semibold, design: .default))
            .tracking(0.25)
            .foregroundStyle(color)
    }
}

struct HardwareLED: View {
    let color: Color
    var isLit: Bool = true
    var size: CGFloat = 6

    var body: some View {
        Circle()
            .fill(isLit ? color : Color.white.opacity(0.22))
            .frame(width: size, height: size)
            .shadow(color: isLit ? color.opacity(0.45) : .clear, radius: isLit ? 2 : 0)
    }
}

// MARK: - Liquid Glass Inspector Cards & Studio Pills

struct HardwarePanelCard<Content: View>: View {
    let title: String?
    let badge: String?
    @ViewBuilder let content: Content

    init(
        title: String? = nil,
        badge: String? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.badge = badge
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            if title != nil || badge != nil {
                HStack(spacing: 8) {
                    if let title {
                        Text(title)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.68))
                    }
                    Spacer()
                    if let badge {
                        Text(badge)
                            .font(.system(size: 11, weight: .medium).monospacedDigit())
                            .foregroundStyle(HardwarePalette.cyan)
                    }
                }
            }
            content
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct HardwareKeycapStyle: ButtonStyle {
    var isActive: Bool = false
    var accent: Color = HardwarePalette.cyan
    var cornerRadius: CGFloat = 12

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        configuration.label
            .liquidGlass(
                in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous),
                tint: isActive ? accent.opacity(0.45) : nil,
                interactive: true
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(
                        isActive ? accent.opacity(0.55) : Color.white.opacity(0.10),
                        lineWidth: 1
                    )
            )
            .scaleEffect(pressed ? 0.96 : 1.0)
            .opacity(pressed ? 0.88 : 1.0)
            .animation(.easeOut(duration: 0.10), value: pressed)
    }
}

struct HardwareKeycapButton<Label: View>: View {
    var isActive: Bool = false
    var accent: Color = HardwarePalette.cyan
    var cornerRadius: CGFloat = 12
    let action: () -> Void
    @ViewBuilder let label: Label

    init(
        isActive: Bool = false,
        accent: Color = HardwarePalette.cyan,
        cornerRadius: CGFloat = 12,
        action: @escaping () -> Void,
        @ViewBuilder label: () -> Label
    ) {
        self.isActive = isActive
        self.accent = accent
        self.cornerRadius = cornerRadius
        self.action = action
        self.label = label()
    }

    var body: some View {
        Button(action: action) {
            label
        }
        .buttonStyle(HardwareKeycapStyle(isActive: isActive, accent: accent, cornerRadius: cornerRadius))
    }
}

// MARK: - Studio Inspector Rows

struct HardwareToggleRow: View {
    let title: String
    var subtitle: String? = nil
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.92))
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.white.opacity(0.54))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            Toggle("", isOn: $isOn)
                .labelsHidden()
                .tint(HardwarePalette.cyan)
        }
    }
}

struct HardwareSliderRow: View {
    let title: String
    let valueText: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double? = nil
    var minLabel: String? = nil
    var maxLabel: String? = nil
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.92))
                Spacer()
                Text(valueText)
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.92))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .liquidGlass(in: Capsule(style: .continuous))
            }

            if let step {
                Slider(value: $value, in: range, step: step)
                    .tint(HardwarePalette.cyan)
            } else {
                Slider(value: $value, in: range)
                    .tint(HardwarePalette.cyan)
            }

            if minLabel != nil || maxLabel != nil {
                HStack {
                    if let minLabel {
                        Text(minLabel)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.45))
                    }
                    Spacer()
                    if let maxLabel {
                        Text(maxLabel)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.45))
                    }
                }
            }

            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.white.opacity(0.54))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct HardwareNavRow: View {
    let title: String
    let valueText: String
    var subtitle: String? = nil
    var isDestructive: Bool = false

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(isDestructive ? HardwarePalette.danger : .white.opacity(0.92))
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.white.opacity(0.54))
                }
            }
            Spacer(minLength: 8)
            Text(valueText)
                .font(.system(size: 12.5, weight: .medium).monospacedDigit())
                .foregroundStyle(.white.opacity(0.62))
                .lineLimit(1)
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.38))
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
    }
}

struct HardwareDivider: View {
    var body: some View {
        Rectangle()
            .fill(HardwarePalette.hairline)
            .frame(height: 1)
    }
}

// MARK: - Liquid Glass Final Cut Pro Style Jog Wheel

enum TouchRingMode: String, CaseIterable, Identifiable, Sendable {
    case brushSize
    case canvasZoom
    case scroll

    var id: String { rawValue }

    var title: String {
        switch self {
        case .brushSize: return "Brush"
        case .canvasZoom: return "Zoom"
        case .scroll: return "Scroll"
        }
    }

    var symbol: String {
        switch self {
        case .brushSize: return "paintbrush.pointed"
        case .canvasZoom: return "magnifyingglass"
        case .scroll: return "arrow.up.and.down"
        }
    }

    func next() -> TouchRingMode {
        let all = Self.allCases
        guard let idx = all.firstIndex(of: self) else { return .brushSize }
        return all[(idx + 1) % all.count]
    }
}

struct HardwareTouchRing: View {
    @Binding var mode: TouchRingMode
    let onStep: (Int) -> Void

    @State private var lastAngle: Double?
    @State private var accumulatedAngle: Double = 0
    @State private var dialMarkerAngle: Double = 0
    @State private var isTouching = false

    private let stepAngleRadians: Double = .pi / 10.0 // 18° per detent
    private let diameter: CGFloat = 86

    var body: some View {
        LiquidGlassGroup(spacing: 6) {
            ZStack {
                Circle()
                    .fill(Color.clear)
                    .liquidGlass(
                        in: Circle(),
                        tint: isTouching ? HardwarePalette.amber.opacity(0.30) : nil,
                        interactive: true
                    )
                    .overlay(
                        Circle()
                            .stroke(
                                isTouching ? HardwarePalette.amber.opacity(0.7) : Color.white.opacity(0.12),
                                lineWidth: 1
                            )
                    )

                ForEach(0..<36, id: \.self) { index in
                    let isMajor = index % 9 == 0
                    Rectangle()
                        .fill(
                            isTouching && isMajor
                                ? HardwarePalette.amber
                                : Color.white.opacity(isMajor ? 0.34 : 0.12)
                        )
                        .frame(width: 1, height: isMajor ? 5 : 3)
                        .offset(y: -(diameter / 2 - 6))
                        .rotationEffect(.degrees(Double(index) * 10.0))
                }

                Circle()
                    .fill(isTouching ? HardwarePalette.amber : Color.white.opacity(0.75))
                    .frame(width: 5, height: 5)
                    .offset(y: -(diameter / 2 - 14))
                    .rotationEffect(.radians(dialMarkerAngle))

                Button {
                    mode = mode.next()
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                } label: {
                    VStack(spacing: 2) {
                        Image(systemName: mode.symbol)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(isTouching ? HardwarePalette.amber : .white.opacity(0.95))
                        Text(mode.title)
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.72))
                    }
                    .frame(width: 42, height: 42)
                    .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .liquidGlass(
                    in: Circle(),
                    tint: isTouching ? HardwarePalette.amber.opacity(0.35) : nil,
                    interactive: true
                )
            }
        }
        .frame(width: diameter, height: diameter)
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 2)
                .onChanged { value in
                    let center = CGPoint(x: diameter / 2, y: diameter / 2)
                    let dx = value.location.x - center.x
                    let dy = value.location.y - center.y
                    let radius = hypot(dx, dy)
                    guard radius >= 20 else { return }

                    isTouching = true
                    let angle = atan2(dy, dx)
                    guard let prev = lastAngle else {
                        lastAngle = angle
                        return
                    }
                    var delta = angle - prev
                    if delta > .pi { delta -= 2 * .pi }
                    if delta < -.pi { delta += 2 * .pi }
                    lastAngle = angle

                    dialMarkerAngle += delta
                    accumulatedAngle += delta

                    let steps = Int((accumulatedAngle / stepAngleRadians).rounded(.towardZero))
                    if steps != 0 {
                        accumulatedAngle -= Double(steps) * stepAngleRadians
                        onStep(steps)
                        UISelectionFeedbackGenerator().selectionChanged()
                    }
                }
                .onEnded { _ in
                    lastAngle = nil
                    accumulatedAngle = 0
                    isTouching = false
                }
        )
        .accessibilityLabel("Jog wheel \(mode.title)")
    }
}
