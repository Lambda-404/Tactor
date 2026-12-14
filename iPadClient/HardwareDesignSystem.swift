import SwiftUI
import UIKit

// MARK: - Tactor Unified Design System Primitives (Google AI Visual Design)

enum HardwarePalette {
    private static let darkPalette = TactorPalette.dark()

    static let chassis = darkPalette.canvasChassis
    static let recessed = darkPalette.surfaceRecessed
    static let surface = darkPalette.canvasPad
    static let drawer = darkPalette.surfaceElevated
    static let keycapTop = darkPalette.surfaceRaised
    static let keycapBottom = darkPalette.surfaceRaised
    static let hairline = darkPalette.boundary
    static let topBevel = darkPalette.boundaryStrong

    static let cyan = darkPalette.energyMid
    static let amber = darkPalette.tactileMid
    static let green = darkPalette.statusSuccess
    static let danger = darkPalette.statusDanger

    static let uiCyan = darkPalette.uiEnergyMid
    static let uiAmber = darkPalette.uiTactileMid
}

// MARK: - Floating Chrome Group & Shell Helpers

struct LiquidGlassGroup<Content: View>: View {
    let spacing: CGFloat
    @ViewBuilder let content: Content

    init(spacing: CGFloat = 10, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    var body: some View {
        content
    }
}

extension View {
    @ViewBuilder
    func liquidGlass<S: InsettableShape>(
        in shape: S,
        tint: Color? = nil,
        interactive: Bool = false
    ) -> some View {
        let _ = interactive
        self.tactorChromeShell(in: shape, tint: tint)
    }
}

struct SilkscreenText: View {
    let title: String
    var color: Color? = nil
    var size: CGFloat = 11
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    init(_ title: String, color: Color? = nil, size: CGFloat = 11) {
        self.title = title
        self.color = color
        self.size = size
    }

    var body: some View {
        let palette = TactorPalette.resolved(for: colorScheme, contrast: contrast)
        Text(title)
            .font(.system(size: size, weight: .semibold, design: .default))
            .tracking(0.25)
            .foregroundStyle(color ?? palette.inkSecondary)
    }
}

struct HardwareLED: View {
    let color: Color
    var isLit: Bool = true
    var size: CGFloat = 6
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let palette = TactorPalette.resolved(for: colorScheme, contrast: contrast)
        Circle()
            .fill(isLit ? color : palette.inkMuted.opacity(0.35))
            .frame(width: size, height: size)
            .overlay {
                if isLit && palette.isHighContrast {
                    Circle()
                        .strokeBorder(palette.inkPrimary.opacity(0.6), lineWidth: 1)
                }
            }
            .shadow(
                color: (isLit && !palette.isHighContrast) ? color.opacity(palette.isDark ? 0.50 : 0.25) : .clear,
                radius: isLit ? 3 : 0
            )
    }
}

// MARK: - Opaque Reading Cards & Tactile Keycaps

struct HardwarePanelCard<Content: View>: View {
    let title: String?
    let badge: String?
    var ramp: TactorRampKind? = nil
    @ViewBuilder let content: Content

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    init(
        title: String? = nil,
        badge: String? = nil,
        ramp: TactorRampKind? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.badge = badge
        self.ramp = ramp
        self.content = content()
    }

    var body: some View {
        let palette = TactorPalette.resolved(for: colorScheme, contrast: contrast)

        VStack(alignment: .leading, spacing: 11) {
            if title != nil || badge != nil {
                HStack(spacing: 8) {
                    if let title {
                        Text(title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.inkSecondary)
                    }
                    Spacer()
                    if let badge {
                        Text(badge)
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(palette.energyBadgeInk)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(palette.energyMid.opacity(palette.isDark ? 0.16 : 0.10))
                            )
                    }
                }
            }
            content
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(palette.surfaceElevated)
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(
                            palette.boundary.opacity(palette.isHighContrast ? 0.9 : 0.42),
                            lineWidth: palette.isHighContrast ? 1.0 : 0.5
                        )
                )
                .allowsHitTesting(false)
        )
    }
}

struct WorkspaceHeaderBar<Trailing: View>: View {
    let title: String
    let showBack: Bool
    let onBack: (() -> Void)?
    @ViewBuilder let trailing: Trailing

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    init(
        title: String,
        showBack: Bool = false,
        onBack: (() -> Void)? = nil,
        @ViewBuilder trailing: () -> Trailing = { EmptyView() }
    ) {
        self.title = title
        self.showBack = showBack
        self.onBack = onBack
        self.trailing = trailing()
    }

    var body: some View {
        let palette = TactorPalette.resolved(for: colorScheme, contrast: contrast)

        VStack(spacing: 0) {
            HStack(spacing: 10) {
                if showBack, let onBack {
                    Button(action: onBack) {
                        HStack(spacing: 4) {
                            Image(systemName: "chevron.left")
                                .font(.subheadline.weight(.semibold))
                            Text("Back")
                                .font(.subheadline.weight(.semibold))
                        }
                        .foregroundStyle(palette.energyBadgeInk)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }

                Text(title)
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)

                Spacer(minLength: 8)

                trailing
            }
            .padding(.horizontal, 16)
            .frame(height: 50)
            .background(palette.surfaceElevated)

            Rectangle()
                .fill(palette.boundary.opacity(0.65))
                .frame(height: 0.5)
        }
    }
}

struct HardwareKeycapStyle: ButtonStyle {
    var isActive: Bool = false
    var ramp: TactorRampKind = .coolEnergy
    var customAccent: Color? = nil
    var cornerRadius: CGFloat = 11

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let palette = TactorPalette.resolved(for: colorScheme, contrast: contrast)
        let pressed = configuration.isPressed
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let activeColor: Color = customAccent ?? (ramp == .coolEnergy ? palette.energyMid : palette.tactileMid)

        configuration.label
            .foregroundStyle(palette.inkPrimary)
            .background {
                ZStack {
                    shape
                        .fill(palette.surfaceRaised)
                    if isActive {
                        shape
                            .fill(activeColor.opacity(palette.isDark ? 0.18 : 0.12))
                    } else if pressed {
                        shape
                            .fill(palette.inkPrimary.opacity(0.06))
                    }
                }
                .allowsHitTesting(false)
            }
            .overlay {
                if isActive {
                    shape
                        .strokeBorder(activeColor, lineWidth: palette.isHighContrast ? 2.0 : 1.5)
                        .allowsHitTesting(false)
                } else {
                    shape
                        .strokeBorder(
                            pressed ? palette.boundaryStrong : palette.boundary,
                            lineWidth: 1
                        )
                        .allowsHitTesting(false)
                }
            }
            .scaleEffect((pressed && !reduceMotion) ? 0.97 : 1.0)
            .opacity(pressed ? 0.90 : 1.0)
            .animation(TactorMotion.resolve(TactorMotion.press, reduceMotion: reduceMotion), value: pressed)
    }
}

struct HardwareKeycapButton<Label: View>: View {
    var isActive: Bool = false
    var ramp: TactorRampKind = .coolEnergy
    var customAccent: Color? = nil
    var cornerRadius: CGFloat = 11
    let action: () -> Void
    @ViewBuilder let label: Label

    init(
        isActive: Bool = false,
        ramp: TactorRampKind = .coolEnergy,
        cornerRadius: CGFloat = 11,
        action: @escaping () -> Void,
        @ViewBuilder label: () -> Label
    ) {
        self.isActive = isActive
        self.ramp = ramp
        self.customAccent = nil
        self.cornerRadius = cornerRadius
        self.action = action
        self.label = label()
    }

    init(
        isActive: Bool = false,
        accent: Color,
        cornerRadius: CGFloat = 11,
        action: @escaping () -> Void,
        @ViewBuilder label: () -> Label
    ) {
        self.isActive = isActive
        self.ramp = .coolEnergy
        self.customAccent = accent
        self.cornerRadius = cornerRadius
        self.action = action
        self.label = label()
    }

    var body: some View {
        Button(action: action) {
            label
        }
        .buttonStyle(
            HardwareKeycapStyle(
                isActive: isActive,
                ramp: ramp,
                customAccent: customAccent,
                cornerRadius: cornerRadius
            )
        )
    }
}

// MARK: - Studio Inspector Rows (Theme-Aware & High-Contrast Ready)

struct HardwareToggleRow: View {
    let title: String
    var subtitle: String? = nil
    @Binding var isOn: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let palette = TactorPalette.resolved(for: colorScheme, contrast: contrast)
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body)
                    .foregroundStyle(palette.inkPrimary)
                if let subtitle {
                    Text(subtitle)
                        .font(.footnote)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            Toggle("", isOn: $isOn)
                .labelsHidden()
                .tint(palette.energyMid)
        }
        .frame(minHeight: 44)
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

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let palette = TactorPalette.resolved(for: colorScheme, contrast: contrast)
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                    .font(.body)
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
                Text(valueText)
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .background(
                        Capsule(style: .continuous)
                            .fill(palette.surfaceRaised)
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(palette.boundary, lineWidth: 1)
                            )
                    )
            }

            if let step {
                Slider(value: $value, in: range, step: step)
                    .tint(palette.energyMid)
            } else {
                Slider(value: $value, in: range)
                    .tint(palette.energyMid)
            }

            if minLabel != nil || maxLabel != nil {
                HStack {
                    if let minLabel {
                        Text(minLabel)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(palette.inkMuted)
                    }
                    Spacer()
                    if let maxLabel {
                        Text(maxLabel)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(palette.inkMuted)
                    }
                }
            }

            if let subtitle {
                Text(subtitle)
                    .font(.footnote)
                    .foregroundStyle(palette.inkSecondary)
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

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let palette = TactorPalette.resolved(for: colorScheme, contrast: contrast)
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body)
                    .foregroundStyle(isDestructive ? palette.statusDanger : palette.inkPrimary)
                if let subtitle {
                    Text(subtitle)
                        .font(.footnote)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            Text(valueText)
                .font(.subheadline.weight(.medium).monospacedDigit())
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(palette.inkMuted)
        }
        .padding(.vertical, 4)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}

struct HardwareDivider: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let palette = TactorPalette.resolved(for: colorScheme, contrast: contrast)
        Rectangle()
            .fill(palette.boundary)
            .frame(height: 1)
    }
}

// MARK: - Appearance Selector Card Component

struct TactorAppearancePicker: View {
    @AppStorage(TactorAppearanceMode.storageKey) private var modeRaw = TactorAppearanceMode.system.rawValue
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    private var selectedMode: TactorAppearanceMode {
        TactorAppearanceMode(rawValue: modeRaw) ?? .system
    }

    var body: some View {
        let palette = TactorPalette.resolved(for: colorScheme, contrast: contrast)
        HStack(spacing: 6) {
            ForEach(TactorAppearanceMode.allCases) { candidate in
                let isSelected = selectedMode == candidate
                HardwareKeycapButton(
                    isActive: isSelected,
                    ramp: .coolEnergy,
                    cornerRadius: 9
                ) {
                    modeRaw = candidate.rawValue
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: candidate.symbol)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(isSelected ? palette.energyBadgeInk : palette.inkSecondary)
                        Text(candidate.title)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(palette.inkPrimary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                }
            }
        }
    }
}

// MARK: - Directional Illuminated Jog Wheel (Solar Amber Tactile Ramp)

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
    var diameter: CGFloat = 64
    let onStep: (Int) -> Void

    @State private var lastAngle: Double?
    @State private var accumulatedAngle: Double = 0
    @State private var dialMarkerAngle: Double = 0
    @State private var isTouching = false

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let stepAngleRadians: Double = .pi / 10.0 // 18° per detent

    private var markerUnitOrigin: UnitPoint {
        // dialMarkerAngle = 0 points straight up (0, -1). Convert to [0, 1] UnitPoint.
        let ux = 0.5 + 0.45 * sin(dialMarkerAngle)
        let uy = 0.5 - 0.45 * cos(dialMarkerAngle)
        return UnitPoint(x: ux, y: uy)
    }

    var body: some View {
        let palette = TactorPalette.resolved(for: colorScheme, contrast: contrast)
        let hubDiameter = max(diameter * 0.52, 32)

        ZStack {
            // 1. Opaque recessed dial track
            Circle()
                .fill(palette.surfaceRecessed)
                .overlay(
                    Circle()
                        .strokeBorder(palette.boundary, lineWidth: 1)
                )
                .tactorIlluminatedRim(
                    in: Circle(),
                    ramp: .warmTactile,
                    intensity: isTouching ? 1.0 : 0.0,
                    coreOrigin: markerUnitOrigin
                )

            // 2. Precision tick detents
            ForEach(0..<36, id: \.self) { index in
                let isMajor = index % 9 == 0
                Rectangle()
                    .fill(
                        isTouching && isMajor
                            ? palette.tactileMid
                            : palette.inkMuted.opacity(isMajor ? 0.55 : 0.22)
                    )
                    .frame(width: 1, height: isMajor ? 4.5 : 2.5)
                    .offset(y: -(diameter / 2 - 4))
                    .rotationEffect(.degrees(Double(index) * 10.0))
                    .allowsHitTesting(false)
            }

            // 3. Detent position bead
            Circle()
                .fill(isTouching ? palette.tactileTip : palette.inkPrimary.opacity(0.82))
                .frame(width: 4.5, height: 4.5)
                .offset(y: -(diameter / 2 - 10))
                .rotationEffect(.radians(dialMarkerAngle))
                .allowsHitTesting(false)

            // 4. Central mode switch hub
            Button {
                mode = mode.next()
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            } label: {
                VStack(spacing: 1) {
                    Image(systemName: mode.symbol)
                        .font(.system(size: diameter < 70 ? 10.5 : 12, weight: .semibold))
                        .foregroundStyle(isTouching ? palette.tactileBadgeInk : palette.inkPrimary)
                    Text(mode.title)
                        .font(.system(size: diameter < 70 ? 7.5 : 8.5, weight: .semibold))
                        .foregroundStyle(palette.inkSecondary)
                }
                .frame(width: hubDiameter, height: hubDiameter)
                .background(
                    Circle()
                        .fill(palette.surfaceRaised)
                        .overlay(
                            Circle()
                                .strokeBorder(
                                    isTouching ? palette.tactileMid : palette.boundaryStrong,
                                    lineWidth: 1
                                )
                        )
                )
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
        }
        .frame(width: diameter, height: diameter)
        .contentShape(Circle())
        .animation(TactorMotion.resolve(TactorMotion.press, reduceMotion: reduceMotion), value: isTouching)
        .gesture(
            DragGesture(minimumDistance: 2)
                .onChanged { value in
                    let center = CGPoint(x: diameter / 2, y: diameter / 2)
                    let dx = value.location.x - center.x
                    let dy = value.location.y - center.y
                    let radius = hypot(dx, dy)
                    guard radius >= (hubDiameter * 0.45) else { return }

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
        .accessibilityLabel("Touch Ring")
        .accessibilityValue(mode.title)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onStep(1)
            case .decrement: onStep(-1)
            @unknown default: break
            }
        }
    }
}
