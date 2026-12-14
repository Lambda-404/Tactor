import AppKit
import SwiftUI

// MARK: - MacHost Unified Tactor Design System (Google AI Visual Design)

enum MacRampKind: Sendable {
    case coolEnergy
    case warmTactile
}

enum MacSurfaceRole: Sendable {
    case elevated
    case raised
    case recessed
}

struct MacRGB: Sendable, Equatable {
    let r: Double
    let g: Double
    let b: Double
    var a: Double = 1.0

    var color: Color {
        Color(red: r, green: g, blue: b).opacity(a)
    }

    var nsColor: NSColor {
        NSColor(srgbRed: r, green: g, blue: b, alpha: a)
    }

    /// WCAG 2.2 relative luminance (for sRGB values in 0...1).
    var relativeLuminance: Double {
        func linearize(_ c: Double) -> Double {
            c <= 0.04045 ? (c / 12.92) : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linearize(r) + 0.7152 * linearize(g) + 0.0722 * linearize(b)
    }

    func contrastRatio(against backdrop: MacRGB) -> Double {
        let l1 = max(relativeLuminance, backdrop.relativeLuminance)
        let l2 = min(relativeLuminance, backdrop.relativeLuminance)
        return (l1 + 0.05) / (l2 + 0.05)
    }
}

struct MacPalette: Sendable {
    let isDark: Bool
    let isHighContrast: Bool

    let canvasChassisRGB: MacRGB
    let surfaceElevatedRGB: MacRGB
    let surfaceRaisedRGB: MacRGB
    let surfaceRecessedRGB: MacRGB

    let inkPrimaryRGB: MacRGB
    let inkSecondaryRGB: MacRGB
    let inkMutedRGB: MacRGB
    let inkOnAccentRGB: MacRGB

    let boundaryRGB: MacRGB
    let boundaryStrongRGB: MacRGB
    let focusRingRGB: MacRGB

    let energyBaseRGB: MacRGB
    let energyMidRGB: MacRGB
    let energyTipRGB: MacRGB
    let energyBadgeInkRGB: MacRGB
    let intersectionCoolRGB: MacRGB

    let tactileBaseRGB: MacRGB
    let tactileMidRGB: MacRGB
    let tactileTipRGB: MacRGB
    let tactileBadgeInkRGB: MacRGB
    let intersectionWarmRGB: MacRGB

    let statusSuccessRGB: MacRGB
    let statusWarningRGB: MacRGB
    let statusDangerRGB: MacRGB

    var canvasChassis: Color { canvasChassisRGB.color }
    var surfaceElevated: Color { surfaceElevatedRGB.color }
    var surfaceRaised: Color { surfaceRaisedRGB.color }
    var surfaceRecessed: Color { surfaceRecessedRGB.color }

    var inkPrimary: Color { inkPrimaryRGB.color }
    var inkSecondary: Color { inkSecondaryRGB.color }
    var inkMuted: Color { inkMutedRGB.color }
    var inkOnAccent: Color { inkOnAccentRGB.color }

    var boundary: Color { boundaryRGB.color }
    var boundaryStrong: Color { boundaryStrongRGB.color }
    var focusRing: Color { focusRingRGB.color }

    var energyBase: Color { energyBaseRGB.color }
    var energyMid: Color { energyMidRGB.color }
    var energyTip: Color { energyTipRGB.color }
    var energyBadgeInk: Color { energyBadgeInkRGB.color }
    var intersectionCool: Color { intersectionCoolRGB.color }

    var tactileBase: Color { tactileBaseRGB.color }
    var tactileMid: Color { tactileMidRGB.color }
    var tactileTip: Color { tactileTipRGB.color }
    var tactileBadgeInk: Color { tactileBadgeInkRGB.color }
    var intersectionWarm: Color { intersectionWarmRGB.color }

    var statusSuccess: Color { statusSuccessRGB.color }
    var statusWarning: Color { statusWarningRGB.color }
    var statusDanger: Color { statusDangerRGB.color }

    static func resolved(
        for scheme: ColorScheme,
        contrast: ColorSchemeContrast = .standard
    ) -> MacPalette {
        let high = (contrast == .increased)
        switch scheme {
        case .light:
            return light(highContrast: high)
        case .dark:
            return dark(highContrast: high)
        @unknown default:
            return dark(highContrast: high)
        }
    }

    static func dark(highContrast: Bool = false) -> MacPalette {
        MacPalette(
            isDark: true,
            isHighContrast: highContrast,
            canvasChassisRGB: MacRGB(r: 0.063, g: 0.067, b: 0.075),          // #101113
            surfaceElevatedRGB: MacRGB(r: 0.063, g: 0.067, b: 0.075),        // #101113
            surfaceRaisedRGB: MacRGB(r: 0.098, g: 0.102, b: 0.114),          // #191A1D
            surfaceRecessedRGB: MacRGB(r: 0.047, g: 0.051, b: 0.059),        // #0C0D0F
            inkPrimaryRGB: MacRGB(r: 0.945, g: 0.949, b: 0.957),             // #F1F2F4
            inkSecondaryRGB: highContrast
                ? MacRGB(r: 0.796, g: 0.816, b: 0.855)                       // #CBD0DA
                : MacRGB(r: 0.663, g: 0.686, b: 0.729),                      // #A9AFBA
            inkMutedRGB: highContrast
                ? MacRGB(r: 0.706, g: 0.729, b: 0.776)                       // #B4BAC6
                : MacRGB(r: 0.545, g: 0.569, b: 0.616),                      // #8B919D
            inkOnAccentRGB: MacRGB(r: 0.063, g: 0.067, b: 0.075),            // #101113
            boundaryRGB: MacRGB(r: 0.945, g: 0.949, b: 0.957, a: highContrast ? 0.34 : 0.14),
            boundaryStrongRGB: MacRGB(r: 0.945, g: 0.949, b: 0.957, a: highContrast ? 0.52 : 0.24),
            focusRingRGB: MacRGB(r: 0.604, g: 0.718, b: 1.000),              // #9AB7FF
            energyBaseRGB: MacRGB(r: 0.357, g: 0.510, b: 0.910),             // #5B82E8
            energyMidRGB: MacRGB(r: 0.604, g: 0.718, b: 1.000),              // #9AB7FF
            energyTipRGB: MacRGB(r: 0.769, g: 0.843, b: 1.000),              // #C4D7FF
            energyBadgeInkRGB: MacRGB(r: 0.604, g: 0.718, b: 1.000),         // #9AB7FF
            intersectionCoolRGB: MacRGB(r: 0.686, g: 0.620, b: 1.000),       // #AF9EFF
            tactileBaseRGB: MacRGB(r: 0.851, g: 0.467, b: 0.024),            // #D97706
            tactileMidRGB: MacRGB(r: 0.961, g: 0.620, b: 0.043),             // #F59E0B
            tactileTipRGB: MacRGB(r: 0.992, g: 0.878, b: 0.278),             // #FDE047
            tactileBadgeInkRGB: MacRGB(r: 0.988, g: 0.753, b: 0.180),        // #FCC02E
            intersectionWarmRGB: MacRGB(r: 1.000, g: 0.671, b: 0.369),       // #FFAB5E
            statusSuccessRGB: MacRGB(r: 0.204, g: 0.827, b: 0.600),          // #34D399
            statusWarningRGB: MacRGB(r: 0.984, g: 0.749, b: 0.141),          // #FBBF24
            statusDangerRGB: MacRGB(r: 0.973, g: 0.443, b: 0.443)            // #F87171
        )
    }

    static func light(highContrast: Bool = false) -> MacPalette {
        MacPalette(
            isDark: false,
            isHighContrast: highContrast,
            canvasChassisRGB: MacRGB(r: 1.000, g: 1.000, b: 1.000),          // #FFFFFF
            surfaceElevatedRGB: MacRGB(r: 1.000, g: 1.000, b: 1.000),        // #FFFFFF
            surfaceRaisedRGB: MacRGB(r: 0.945, g: 0.949, b: 0.957),          // #F1F2F4
            surfaceRecessedRGB: MacRGB(r: 0.910, g: 0.918, b: 0.929),        // #E8EAED
            inkPrimaryRGB: MacRGB(r: 0.078, g: 0.082, b: 0.094),             // #141518
            inkSecondaryRGB: highContrast
                ? MacRGB(r: 0.180, g: 0.200, b: 0.231)                       // #2E333B
                : MacRGB(r: 0.333, g: 0.357, b: 0.400),                      // #555B66
            inkMutedRGB: highContrast
                ? MacRGB(r: 0.235, g: 0.259, b: 0.294)                       // #3C424B
                : MacRGB(r: 0.365, g: 0.392, b: 0.439),                      // #5D6470
            inkOnAccentRGB: MacRGB(r: 1.000, g: 1.000, b: 1.000),            // #FFFFFF
            boundaryRGB: MacRGB(r: 0.078, g: 0.082, b: 0.094, a: highContrast ? 0.34 : 0.12),
            boundaryStrongRGB: MacRGB(r: 0.078, g: 0.082, b: 0.094, a: highContrast ? 0.50 : 0.22),
            focusRingRGB: MacRGB(r: 0.141, g: 0.357, b: 0.906),              // #245BE7
            energyBaseRGB: MacRGB(r: 0.102, g: 0.271, b: 0.722),             // #1A45B8
            energyMidRGB: MacRGB(r: 0.141, g: 0.357, b: 0.906),              // #245BE7
            energyTipRGB: MacRGB(r: 0.294, g: 0.482, b: 0.961),              // #4B7BF5
            energyBadgeInkRGB: MacRGB(r: 0.141, g: 0.357, b: 0.906),         // #245BE7
            intersectionCoolRGB: MacRGB(r: 0.427, g: 0.290, b: 1.000),       // #6D4AFF
            tactileBaseRGB: MacRGB(r: 0.706, g: 0.325, b: 0.035),            // #B45309
            tactileMidRGB: MacRGB(r: 0.851, g: 0.467, b: 0.024),             // #D97706
            tactileTipRGB: MacRGB(r: 0.961, g: 0.620, b: 0.043),             // #F59E0B
            tactileBadgeInkRGB: MacRGB(r: 0.663, g: 0.298, b: 0.027),        // #A94C07
            intersectionWarmRGB: MacRGB(r: 0.918, g: 0.345, b: 0.047),       // #EA580C
            statusSuccessRGB: MacRGB(r: 0.016, g: 0.471, b: 0.341),          // #047857
            statusWarningRGB: MacRGB(r: 0.706, g: 0.325, b: 0.035),          // #B45309
            statusDangerRGB: MacRGB(r: 0.863, g: 0.149, b: 0.149)            // #DC2626
        )
    }

    func rampColors(_ kind: MacRampKind) -> [Color] {
        switch kind {
        case .coolEnergy: return [energyBase, energyMid, energyTip]
        case .warmTactile: return [tactileBase, tactileMid, tactileTip]
        }
    }

    func linearRamp(
        _ kind: MacRampKind = .coolEnergy,
        startPoint: UnitPoint = .topLeading,
        endPoint: UnitPoint = .bottomTrailing
    ) -> LinearGradient {
        LinearGradient(colors: rampColors(kind), startPoint: startPoint, endPoint: endPoint)
    }

    func surfaceFill(_ role: MacSurfaceRole) -> Color {
        switch role {
        case .elevated: return surfaceElevated
        case .raised: return surfaceRaised
        case .recessed: return surfaceRecessed
        }
    }
}

enum MacMotion {
    static let press = Animation.timingCurve(0.2, 0.75, 0.25, 1.0, duration: 0.09)
    static let enter = Animation.timingCurve(0.2, 0.75, 0.25, 1.0, duration: 0.20)
    static let handoff = Animation.timingCurve(0.2, 0.75, 0.25, 1.0, duration: 0.18)
    static let driftCycleSeconds: Double = 2.4

    static func resolve(_ animation: Animation, reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : animation
    }
}

// MARK: - MacHost Layered Illumination & Studio Primitives

private struct MacIlluminatedRimModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    let ramp: MacRampKind
    let intensity: Double
    let coreOrigin: UnitPoint
    let isDrifting: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var driftPhase = false

    func body(content: Content) -> some View {
        let palette = MacPalette.resolved(for: colorScheme, contrast: contrast)
        let clamped = min(max(intensity, 0), 1)
        let colors = palette.rampColors(ramp)
        let midColor = ramp == .coolEnergy ? palette.energyMid : palette.tactileMid
        let tipColor = ramp == .coolEnergy ? palette.energyTip : palette.tactileTip
        let shouldDrift = isDrifting && clamped > 0.05 && !reduceMotion

        let effectiveOrigin: UnitPoint = shouldDrift
            ? UnitPoint(
                x: min(max(coreOrigin.x + (driftPhase ? 0.22 : -0.04), 0.05), 0.95),
                y: coreOrigin.y
            )
            : coreOrigin

        content
            .overlay {
                if clamped > 0.01 {
                    ZStack {
                        if !palette.isHighContrast {
                            shape
                                .fill(
                                    RadialGradient(
                                        colors: [
                                            midColor.opacity((palette.isDark ? 0.24 : 0.14) * clamped),
                                            tipColor.opacity((palette.isDark ? 0.08 : 0.04) * clamped),
                                            Color.clear
                                        ],
                                        center: effectiveOrigin,
                                        startRadius: 2,
                                        endRadius: 120
                                    )
                                )
                        }
                        shape
                            .strokeBorder(
                                LinearGradient(
                                    colors: colors.map { $0.opacity(clamped) },
                                    startPoint: effectiveOrigin,
                                    endPoint: UnitPoint(x: 1 - effectiveOrigin.x * 0.5, y: 1)
                                ),
                                lineWidth: palette.isHighContrast ? 2.0 : 1.4
                            )
                    }
                    .allowsHitTesting(false)
                }
            }
            .shadow(
                color: (!palette.isHighContrast && clamped > 0.05)
                    ? midColor.opacity((palette.isDark ? 0.22 : 0.10) * clamped)
                    : .clear,
                radius: palette.isDark ? 12 : 6,
                x: 0,
                y: 0
            )
            .onAppear {
                if shouldDrift {
                    withAnimation(
                        .easeInOut(duration: MacMotion.driftCycleSeconds)
                        .repeatForever(autoreverses: true)
                    ) {
                        driftPhase = true
                    }
                }
            }
            .onChange(of: shouldDrift) { _, active in
                if active {
                    withAnimation(
                        .easeInOut(duration: MacMotion.driftCycleSeconds)
                        .repeatForever(autoreverses: true)
                    ) {
                        driftPhase = true
                    }
                } else {
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        driftPhase = false
                    }
                }
            }
    }
}

extension View {
    func macIlluminatedRim<S: InsettableShape>(
        in shape: S,
        ramp: MacRampKind = .coolEnergy,
        intensity: Double = 1.0,
        coreOrigin: UnitPoint = .topLeading,
        isDrifting: Bool = false
    ) -> some View {
        modifier(
            MacIlluminatedRimModifier(
                shape: shape,
                ramp: ramp,
                intensity: intensity,
                coreOrigin: coreOrigin,
                isDrifting: isDrifting
            )
        )
    }
}

struct MacStudioCard<HeaderTrailing: View, Content: View>: View {
    let title: String?
    let badge: String?
    var cornerRadius: CGFloat = 16
    @ViewBuilder let headerTrailing: HeaderTrailing
    @ViewBuilder let content: Content

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    init(
        title: String? = nil,
        badge: String? = nil,
        cornerRadius: CGFloat = 16,
        @ViewBuilder headerTrailing: () -> HeaderTrailing,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.badge = badge
        self.cornerRadius = cornerRadius
        self.headerTrailing = headerTrailing()
        self.content = content()
    }

    init(
        title: String? = nil,
        badge: String? = nil,
        cornerRadius: CGFloat = 16,
        @ViewBuilder content: () -> Content
    ) where HeaderTrailing == EmptyView {
        self.title = title
        self.badge = badge
        self.cornerRadius = cornerRadius
        self.headerTrailing = EmptyView()
        self.content = content()
    }

    var body: some View {
        let palette = MacPalette.resolved(for: colorScheme, contrast: contrast)
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        VStack(alignment: .leading, spacing: 12) {
            if title != nil || badge != nil || HeaderTrailing.self != EmptyView.self {
                HStack(spacing: 8) {
                    if let title {
                        Text(title)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(palette.inkPrimary)
                    }
                    if let badge {
                        Text(badge)
                            .font(.system(size: 11, weight: .semibold).monospacedDigit())
                            .foregroundStyle(palette.energyBadgeInk)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2.5)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(palette.energyMid.opacity(palette.isDark ? 0.15 : 0.10))
                            )
                    }
                    Spacer()
                    headerTrailing
                }
            }
            content
        }
        .padding(16)
        .background(
            shape
                .fill(palette.surfaceElevated)
                .overlay(
                    shape.strokeBorder(palette.boundary, lineWidth: 1)
                )
        )
    }
}

struct MacChipButtonStyle: ButtonStyle {
    var isSelected: Bool = false
    var ramp: MacRampKind = .coolEnergy
    var isDestructive: Bool = false
    var cornerRadius: CGFloat = 9

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let palette = MacPalette.resolved(for: colorScheme, contrast: contrast)
        let pressed = configuration.isPressed
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let activeInk: Color = isDestructive
            ? palette.statusDanger
            : (isSelected
                ? (ramp == .coolEnergy ? palette.energyBadgeInk : palette.tactileBadgeInk)
                : palette.inkPrimary)

        configuration.label
            .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
            .foregroundStyle(activeInk)
            .padding(.horizontal, 12)
            .padding(.vertical, 6.5)
            .background(
                shape
                    .fill(
                        isDestructive
                            ? palette.statusDanger.opacity(pressed ? 0.18 : 0.10)
                            : (isSelected
                                ? (ramp == .coolEnergy ? palette.energyMid : palette.tactileMid)
                                    .opacity(palette.isDark ? 0.18 : 0.12)
                                : palette.surfaceRaised)
                    )
            )
            .overlay {
                if isDestructive {
                    shape.strokeBorder(palette.statusDanger.opacity(0.55), lineWidth: 1)
                } else if isSelected {
                    Color.clear
                        .macIlluminatedRim(
                            in: shape,
                            ramp: ramp,
                            intensity: pressed ? 1.0 : 0.90,
                            coreOrigin: .topLeading
                        )
                } else {
                    shape.strokeBorder(pressed ? palette.boundaryStrong : palette.boundary, lineWidth: 1)
                }
            }
            .scaleEffect((pressed && !reduceMotion) ? 0.98 : 1.0)
            .animation(MacMotion.resolve(MacMotion.press, reduceMotion: reduceMotion), value: pressed)
    }
}

struct MacPrimaryButtonStyle: ButtonStyle {
    var cornerRadius: CGFloat = 10

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let palette = MacPalette.resolved(for: colorScheme, contrast: contrast)
        let pressed = configuration.isPressed
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        configuration.label
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(palette.inkOnAccent)
            .padding(.horizontal, 14)
            .padding(.vertical, 7.5)
            .background(
                shape
                    .fill(palette.energyMid)
            )
            .scaleEffect((pressed && !reduceMotion) ? 0.98 : 1.0)
            .opacity(pressed ? 0.90 : 1.0)
            .animation(MacMotion.resolve(MacMotion.press, reduceMotion: reduceMotion), value: pressed)
    }
}

struct MacStatusPill: View {
    enum Kind {
        case active
        case pending
        case warning
        case danger
        case neutral
    }

    let title: String
    let kind: Kind

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let palette = MacPalette.resolved(for: colorScheme, contrast: contrast)
        let dotColor: Color = switch kind {
        case .active: palette.statusSuccess
        case .pending: palette.energyMid
        case .warning: palette.statusWarning
        case .danger: palette.statusDanger
        case .neutral: palette.inkMuted
        }

        HStack(spacing: 6) {
            Circle()
                .fill(dotColor)
                .frame(width: 6.5, height: 6.5)
            Text(title)
                .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(palette.inkPrimary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4.5)
        .background(
            Capsule(style: .continuous)
                .fill(palette.surfaceRaised)
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(dotColor.opacity(0.45), lineWidth: 1)
                )
        )
    }
}
