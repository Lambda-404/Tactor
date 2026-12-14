import SwiftUI
import UIKit

// MARK: - Appearance Mode

enum TactorAppearanceMode: String, CaseIterable, Identifiable, Sendable {
    case system
    case dark
    case light

    static let storageKey = "vpad.ui.appearanceMode"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "System"
        case .dark: return "Dark"
        case .light: return "Light"
        }
    }

    var symbol: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .dark: return "moon.stars.fill"
        case .light: return "sun.max.fill"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .dark: return .dark
        case .light: return .light
        }
    }
}

// MARK: - Role-Separated Hue-Shifted Palette (Google AI Visual Design)

enum TactorRampKind: Sendable {
    case coolEnergy
    case warmTactile
}

enum TactorSurfaceRole: Sendable {
    case elevated
    case raised
    case recessed
}

struct TactorPalette: Sendable {
    let isDark: Bool
    let isHighContrast: Bool

    // Canvas & Reading Surfaces (Opaque behind text & inputs)
    let canvasChassis: Color
    let canvasPad: Color
    let canvasPadFocused: Color
    let surfaceElevated: Color
    let surfaceRaised: Color
    let surfaceRecessed: Color

    // Ink Roles (WCAG 2.2 AA >= 4.5:1 against elevated & raised surfaces)
    let inkPrimary: Color
    let inkSecondary: Color
    let inkMuted: Color
    let inkOnAccent: Color

    // Structural Boundaries & Focus
    let boundary: Color
    let boundaryStrong: Color
    let focusRing: Color

    // Primary Cool Energy Ramp (Indigo-Cobalt -> Periwinkle -> Luminous Cyan)
    let energyBase: Color
    let energyMid: Color
    let energyTip: Color
    let energyBadgeInk: Color
    let intersectionCool: Color

    // Tactile Warm Energy Ramp (Solar Amber for Jog Wheel & Held Modifiers)
    let tactileBase: Color
    let tactileMid: Color
    let tactileTip: Color
    let tactileBadgeInk: Color
    let intersectionWarm: Color

    // Semantic Status Colors (paired with glyphs & factual labels)
    let statusSuccess: Color
    let statusWarning: Color
    let statusDanger: Color

    static func resolved(
        for scheme: ColorScheme,
        contrast: ColorSchemeContrast = .standard
    ) -> TactorPalette {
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

    static func dark(highContrast: Bool = false) -> TactorPalette {
        TactorPalette(
            isDark: true,
            isHighContrast: highContrast,
            canvasChassis: Color(red: 0.051, green: 0.055, blue: 0.063),      // #0D0E10
            canvasPad: Color(red: 0.098, green: 0.102, blue: 0.114),          // #191A1D
            canvasPadFocused: Color(red: 0.078, green: 0.082, blue: 0.094),   // #141518
            surfaceElevated: Color(red: 0.078, green: 0.086, blue: 0.102),    // #14161A
            surfaceRaised: Color(red: 0.110, green: 0.122, blue: 0.145),      // #1C1F25
            surfaceRecessed: Color(red: 0.035, green: 0.039, blue: 0.047),    // #090A0C
            inkPrimary: Color(red: 0.945, green: 0.949, blue: 0.957),         // #F1F2F4
            inkSecondary: highContrast
                ? Color(red: 0.796, green: 0.816, blue: 0.855)                // #CBD0DA
                : Color(red: 0.663, green: 0.686, blue: 0.729),               // #A9AFBA
            inkMuted: highContrast
                ? Color(red: 0.706, green: 0.729, blue: 0.776)                // #B4BAC6
                : Color(red: 0.545, green: 0.569, blue: 0.616),               // #8B919D
            inkOnAccent: Color(red: 0.063, green: 0.067, blue: 0.075),        // #101113
            boundary: Color(red: 0.945, green: 0.949, blue: 0.957)
                .opacity(highContrast ? 0.34 : 0.14),
            boundaryStrong: Color(red: 0.945, green: 0.949, blue: 0.957)
                .opacity(highContrast ? 0.52 : 0.24),
            focusRing: Color(red: 0.604, green: 0.718, blue: 1.000),          // #9AB7FF
            energyBase: Color(red: 0.357, green: 0.510, blue: 0.910),         // #5B82E8
            energyMid: Color(red: 0.604, green: 0.718, blue: 1.000),          // #9AB7FF
            energyTip: Color(red: 0.769, green: 0.843, blue: 1.000),          // #C4D7FF
            energyBadgeInk: Color(red: 0.604, green: 0.718, blue: 1.000),     // #9AB7FF
            intersectionCool: Color(red: 0.686, green: 0.620, blue: 1.000),   // #AF9EFF
            tactileBase: Color(red: 0.851, green: 0.467, blue: 0.024),        // #D97706
            tactileMid: Color(red: 0.961, green: 0.620, blue: 0.043),         // #F59E0B
            tactileTip: Color(red: 0.992, green: 0.878, blue: 0.278),         // #FDE047
            tactileBadgeInk: Color(red: 0.988, green: 0.753, blue: 0.180),    // #FCC02E
            intersectionWarm: Color(red: 1.000, green: 0.671, blue: 0.369),   // #FFAB5E
            statusSuccess: Color(red: 0.204, green: 0.827, blue: 0.600),      // #34D399
            statusWarning: Color(red: 0.984, green: 0.749, blue: 0.141),      // #FBBF24
            statusDanger: Color(red: 0.973, green: 0.443, blue: 0.443)        // #F87171
        )
    }

    static func light(highContrast: Bool = false) -> TactorPalette {
        TactorPalette(
            isDark: false,
            isHighContrast: highContrast,
            canvasChassis: Color(red: 0.953, green: 0.957, blue: 0.965),      // #F3F4F6
            canvasPad: Color(red: 0.969, green: 0.973, blue: 0.980),          // #F7F8FA
            canvasPadFocused: Color(red: 0.914, green: 0.922, blue: 0.933),   // #E9EBEE
            surfaceElevated: Color(red: 1.000, green: 1.000, blue: 1.000),    // #FFFFFF
            surfaceRaised: Color(red: 0.918, green: 0.929, blue: 0.945),      // #EAEDF1
            surfaceRecessed: Color(red: 0.890, green: 0.902, blue: 0.925),    // #E3E6EC
            inkPrimary: Color(red: 0.078, green: 0.082, blue: 0.094),         // #141518
            inkSecondary: highContrast
                ? Color(red: 0.180, green: 0.200, blue: 0.231)                // #2E333B
                : Color(red: 0.333, green: 0.357, blue: 0.400),               // #555B66
            inkMuted: highContrast
                ? Color(red: 0.235, green: 0.259, blue: 0.294)                // #3C424B
                : Color(red: 0.365, green: 0.392, blue: 0.439),               // #5D6470
            inkOnAccent: Color.white,                                         // #FFFFFF
            boundary: Color(red: 0.078, green: 0.082, blue: 0.094)
                .opacity(highContrast ? 0.34 : 0.12),
            boundaryStrong: Color(red: 0.078, green: 0.082, blue: 0.094)
                .opacity(highContrast ? 0.50 : 0.22),
            focusRing: Color(red: 0.141, green: 0.357, blue: 0.906),          // #245BE7
            energyBase: Color(red: 0.102, green: 0.271, blue: 0.722),         // #1A45B8
            energyMid: Color(red: 0.141, green: 0.357, blue: 0.906),          // #245BE7
            energyTip: Color(red: 0.294, green: 0.482, blue: 0.961),          // #4B7BF5
            energyBadgeInk: Color(red: 0.141, green: 0.357, blue: 0.906),     // #245BE7
            intersectionCool: Color(red: 0.427, green: 0.290, blue: 1.000),   // #6D4AFF
            tactileBase: Color(red: 0.706, green: 0.325, blue: 0.035),        // #B45309
            tactileMid: Color(red: 0.851, green: 0.467, blue: 0.024),         // #D97706
            tactileTip: Color(red: 0.961, green: 0.620, blue: 0.043),         // #F59E0B
            tactileBadgeInk: Color(red: 0.663, green: 0.298, blue: 0.027),    // #A94C07
            intersectionWarm: Color(red: 0.918, green: 0.345, blue: 0.047),   // #EA580C
            statusSuccess: Color(red: 0.016, green: 0.471, blue: 0.341),      // #047857
            statusWarning: Color(red: 0.706, green: 0.325, blue: 0.035),      // #B45309
            statusDanger: Color(red: 0.863, green: 0.149, blue: 0.149)        // #DC2626
        )
    }

    // MARK: - Gradient Builders

    func rampColors(_ kind: TactorRampKind) -> [Color] {
        switch kind {
        case .coolEnergy:
            return [energyBase, energyMid, energyTip]
        case .warmTactile:
            return [tactileBase, tactileMid, tactileTip]
        }
    }

    func linearRamp(
        _ kind: TactorRampKind = .coolEnergy,
        startPoint: UnitPoint = .topLeading,
        endPoint: UnitPoint = .bottomTrailing
    ) -> LinearGradient {
        LinearGradient(
            colors: rampColors(kind),
            startPoint: startPoint,
            endPoint: endPoint
        )
    }

    func surfaceFill(_ role: TactorSurfaceRole) -> Color {
        switch role {
        case .elevated: return surfaceElevated
        case .raised: return surfaceRaised
        case .recessed: return surfaceRecessed
        }
    }

    // MARK: - UIKit Bridges for 240 Hz Canvas & TransientInkLayer

    var uiCanvasPad: UIColor {
        isDark
            ? UIColor(red: 0.098, green: 0.102, blue: 0.114, alpha: 1.0)
            : UIColor(red: 0.945, green: 0.949, blue: 0.957, alpha: 1.0)
    }

    var uiCanvasPadFocused: UIColor {
        isDark
            ? UIColor(red: 0.078, green: 0.082, blue: 0.094, alpha: 1.0)
            : UIColor(red: 0.914, green: 0.922, blue: 0.933, alpha: 1.0)
    }

    var uiGridDot: UIColor {
        isDark
            ? UIColor(red: 0.945, green: 0.949, blue: 0.957, alpha: 0.065)
            : UIColor(red: 0.078, green: 0.082, blue: 0.094, alpha: 0.065)
    }

    var uiSafetyTrack: UIColor {
        isDark
            ? UIColor(red: 0.945, green: 0.949, blue: 0.957, alpha: 0.12)
            : UIColor(red: 0.078, green: 0.082, blue: 0.094, alpha: 0.12)
    }

    var uiDeadzoneScrim: UIColor {
        if isDark {
            return UIColor(red: 0.031, green: 0.035, blue: 0.043, alpha: isHighContrast ? 0.64 : 0.44)
        }
        return UIColor(red: 0.078, green: 0.082, blue: 0.094, alpha: isHighContrast ? 0.22 : 0.15)
    }

    var uiDeadzoneHatch: UIColor {
        isDark
            ? UIColor(red: 0.945, green: 0.949, blue: 0.957, alpha: 0.08)
            : UIColor(red: 0.078, green: 0.082, blue: 0.094, alpha: 0.08)
    }

    var uiEnergyBase: UIColor {
        isDark
            ? UIColor(red: 0.357, green: 0.510, blue: 0.910, alpha: 1.0)
            : UIColor(red: 0.102, green: 0.271, blue: 0.722, alpha: 1.0)
    }

    var uiEnergyMid: UIColor {
        isDark
            ? UIColor(red: 0.604, green: 0.718, blue: 1.000, alpha: 1.0)
            : UIColor(red: 0.141, green: 0.357, blue: 0.906, alpha: 1.0)
    }

    var uiEnergyTip: UIColor {
        isDark
            ? UIColor(red: 0.769, green: 0.843, blue: 1.000, alpha: 1.0)
            : UIColor(red: 0.294, green: 0.482, blue: 0.961, alpha: 1.0)
    }

    var uiTactileMid: UIColor {
        isDark
            ? UIColor(red: 0.961, green: 0.620, blue: 0.043, alpha: 1.0)
            : UIColor(red: 0.851, green: 0.467, blue: 0.024, alpha: 1.0)
    }

    @MainActor
    var uiSurfaceElevated: UIColor {
        let alpha: CGFloat = UIAccessibility.isReduceTransparencyEnabled ? 1.0 : 0.94
        return isDark
            ? UIColor(red: 0.063, green: 0.067, blue: 0.075, alpha: alpha)
            : UIColor(red: 1.000, green: 1.000, blue: 1.000, alpha: alpha)
    }

    var uiInkPrimary: UIColor {
        isDark
            ? UIColor(red: 0.945, green: 0.949, blue: 0.957, alpha: 0.96)
            : UIColor(red: 0.078, green: 0.082, blue: 0.094, alpha: 0.96)
    }

    var uiBoundary: UIColor {
        isDark
            ? UIColor(red: 0.945, green: 0.949, blue: 0.957, alpha: isHighContrast ? 0.36 : 0.18)
            : UIColor(red: 0.078, green: 0.082, blue: 0.094, alpha: isHighContrast ? 0.34 : 0.14)
    }
}

// MARK: - Motion Choreography Constants (150–220 ms)

enum TactorMotion {
    static let press = Animation.timingCurve(0.2, 0.75, 0.25, 1.0, duration: 0.15)
    static let enter = Animation.timingCurve(0.2, 0.75, 0.25, 1.0, duration: 0.18)
    static let handoff = Animation.timingCurve(0.2, 0.75, 0.25, 1.0, duration: 0.18)
    static let contact = Animation.timingCurve(0.2, 0.75, 0.25, 1.0, duration: 0.20)
    static let drawer = Animation.timingCurve(0.2, 0.75, 0.25, 1.0, duration: 0.22)
    static let driftCycleSeconds: Double = 2.4

    static func resolve(_ animation: Animation, reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : animation
    }
}

// MARK: - Layered Light & Opaque Surface Modifiers (references/light.md)

private struct TactorOpaqueSurfaceModifier: ViewModifier {
    let role: TactorSurfaceRole
    let cornerRadius: CGFloat
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let palette = TactorPalette.resolved(for: colorScheme, contrast: contrast)
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background(
                shape
                    .fill(palette.surfaceFill(role))
                    .overlay(
                        shape
                            .strokeBorder(
                                palette.boundary.opacity(palette.isHighContrast ? 1.0 : 0.55),
                                lineWidth: palette.isHighContrast ? 1.0 : 0.5
                            )
                    )
                    .allowsHitTesting(false)
            )
    }
}

private struct TactorChromeShellModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    let tint: Color?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        let palette = TactorPalette.resolved(for: colorScheme, contrast: contrast)
        let fillOpacity: Double = reduceTransparency ? 1.0 : (palette.isDark ? 0.94 : 0.97)
        content
            .background {
                ZStack {
                    shape
                        .fill(palette.surfaceElevated.opacity(fillOpacity))
                    if let tint, !palette.isHighContrast {
                        shape
                            .fill(tint.opacity(palette.isDark ? 0.14 : 0.08))
                    }
                    shape
                        .strokeBorder(palette.boundaryStrong, lineWidth: 1)
                }
                .allowsHitTesting(false)
            }
    }
}

private struct TactorIlluminatedRimModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    let ramp: TactorRampKind
    let intensity: Double
    let coreOrigin: UnitPoint
    let isDrifting: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var driftPhase = false

    func body(content: Content) -> some View {
        let palette = TactorPalette.resolved(for: colorScheme, contrast: contrast)
        let clamped = min(max(intensity, 0), 1)
        let colors = palette.rampColors(ramp)
        let tipColor = ramp == .coolEnergy ? palette.energyTip : palette.tactileTip
        let midColor = ramp == .coolEnergy ? palette.energyMid : palette.tactileMid
        let shouldAnimateDrift = isDrifting && clamped > 0.05 && !reduceMotion

        let effectiveOrigin: UnitPoint = shouldAnimateDrift
            ? UnitPoint(
                x: min(max(coreOrigin.x + (driftPhase ? 0.24 : -0.04), 0.04), 0.96),
                y: coreOrigin.y
            )
            : coreOrigin

        content
            .overlay {
                if clamped > 0.01 {
                    ZStack {
                        // 1. Directional Core (localized inside edge, suppressed in High Contrast)
                        if !palette.isHighContrast {
                            shape
                                .fill(
                                    RadialGradient(
                                        colors: [
                                            midColor.opacity((palette.isDark ? 0.28 : 0.16) * clamped),
                                            tipColor.opacity((palette.isDark ? 0.10 : 0.05) * clamped),
                                            Color.clear
                                        ],
                                        center: effectiveOrigin,
                                        startRadius: 2,
                                        endRadius: 110
                                    )
                                )
                        }

                        // 2. Crisp Hue-Shifted Edge Rim (1.25 - 1.5pt)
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
                    ? midColor.opacity((palette.isDark ? 0.24 : 0.12) * clamped)
                    : .clear,
                radius: palette.isDark ? 12 : 6,
                x: 0,
                y: 0
            )
            .onAppear {
                if shouldAnimateDrift {
                    withAnimation(
                        .easeInOut(duration: TactorMotion.driftCycleSeconds)
                        .repeatForever(autoreverses: true)
                    ) {
                        driftPhase = true
                    }
                }
            }
            .onChange(of: shouldAnimateDrift) { _, active in
                if active {
                    withAnimation(
                        .easeInOut(duration: TactorMotion.driftCycleSeconds)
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
    func tactorPalette(
        _ colorScheme: ColorScheme,
        contrast: ColorSchemeContrast = .standard
    ) -> TactorPalette {
        TactorPalette.resolved(for: colorScheme, contrast: contrast)
    }

    func tactorSurface(
        _ role: TactorSurfaceRole = .elevated,
        cornerRadius: CGFloat = 16
    ) -> some View {
        modifier(TactorOpaqueSurfaceModifier(role: role, cornerRadius: cornerRadius))
    }

    func tactorChromeShell<S: InsettableShape>(
        in shape: S,
        tint: Color? = nil
    ) -> some View {
        modifier(TactorChromeShellModifier(shape: shape, tint: tint))
    }

    func tactorIlluminatedRim<S: InsettableShape>(
        in shape: S,
        ramp: TactorRampKind = .coolEnergy,
        intensity: Double = 1.0,
        coreOrigin: UnitPoint = .topLeading,
        isDrifting: Bool = false
    ) -> some View {
        modifier(
            TactorIlluminatedRimModifier(
                shape: shape,
                ramp: ramp,
                intensity: intensity,
                coreOrigin: coreOrigin,
                isDrifting: isDrifting
            )
        )
    }
}
