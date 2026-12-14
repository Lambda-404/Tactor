import XCTest
import AppKit
import SwiftUI
import VPadProtocol
@testable import Tactor

final class DesignSystemTests: XCTestCase {

    // MARK: - WCAG 2.2 AA Contrast Verification (Dark & Light Themes)

    func testDarkThemeMeetsWCAGContrastThresholds() {
        let dark = MacPalette.dark(highContrast: false)

        // Primary & secondary ink over elevated and raised surfaces must exceed 4.5:1
        XCTAssertGreaterThanOrEqual(
            dark.inkPrimaryRGB.contrastRatio(against: dark.surfaceElevatedRGB),
            12.0,
            "Dark primary ink should have high contrast on elevated reading surface"
        )
        XCTAssertGreaterThanOrEqual(
            dark.inkSecondaryRGB.contrastRatio(against: dark.surfaceElevatedRGB),
            4.5,
            "Dark secondary ink must meet WCAG 2.2 AA 4.5:1 on elevated surface"
        )
        XCTAssertGreaterThanOrEqual(
            dark.inkSecondaryRGB.contrastRatio(against: dark.surfaceRaisedRGB),
            4.5,
            "Dark secondary ink must meet WCAG 2.2 AA 4.5:1 on raised surface"
        )
        XCTAssertGreaterThanOrEqual(
            dark.inkMutedRGB.contrastRatio(against: dark.surfaceElevatedRGB),
            4.5,
            "Dark muted ink must meet WCAG 2.2 AA 4.5:1 on elevated surface"
        )

        // Semantic badge & status inks over elevated reading cards
        XCTAssertGreaterThanOrEqual(
            dark.energyBadgeInkRGB.contrastRatio(against: dark.surfaceElevatedRGB),
            4.5,
            "Dark energy badge ink must meet 4.5:1 on elevated surface"
        )
        XCTAssertGreaterThanOrEqual(
            dark.tactileBadgeInkRGB.contrastRatio(against: dark.surfaceElevatedRGB),
            4.5,
            "Dark tactile badge ink must meet 4.5:1 on elevated surface"
        )
        XCTAssertGreaterThanOrEqual(
            dark.statusSuccessRGB.contrastRatio(against: dark.surfaceElevatedRGB),
            4.5
        )
        XCTAssertGreaterThanOrEqual(
            dark.statusWarningRGB.contrastRatio(against: dark.surfaceElevatedRGB),
            4.5
        )
        XCTAssertGreaterThanOrEqual(
            dark.statusDangerRGB.contrastRatio(against: dark.surfaceElevatedRGB),
            4.5
        )
        XCTAssertGreaterThanOrEqual(
            dark.inkOnAccentRGB.contrastRatio(against: dark.energyMidRGB),
            4.5,
            "Dark text on accent must meet 4.5:1 against accent fill"
        )
        XCTAssertGreaterThanOrEqual(
            dark.energyMidRGB.contrastRatio(against: dark.surfaceElevatedRGB),
            3.0,
            "Dark accent focus/outline must meet 3.0:1 against shell surface"
        )
        XCTAssertGreaterThanOrEqual(
            dark.energyMidRGB.contrastRatio(against: dark.surfaceRaisedRGB),
            3.0,
            "Dark accent focus/outline must meet 3.0:1 against input surface"
        )
    }

    func testLightThemeMeetsWCAGContrastThresholds() {
        let light = MacPalette.light(highContrast: false)

        XCTAssertGreaterThanOrEqual(
            light.inkPrimaryRGB.contrastRatio(against: light.surfaceElevatedRGB),
            12.0,
            "Light primary ink should have high contrast on white elevated surface"
        )
        XCTAssertGreaterThanOrEqual(
            light.inkSecondaryRGB.contrastRatio(against: light.surfaceElevatedRGB),
            4.5,
            "Light secondary ink must meet WCAG 2.2 AA 4.5:1 on white elevated surface"
        )
        XCTAssertGreaterThanOrEqual(
            light.inkSecondaryRGB.contrastRatio(against: light.surfaceRaisedRGB),
            4.5,
            "Light secondary ink must meet WCAG 2.2 AA 4.5:1 on raised surface"
        )
        XCTAssertGreaterThanOrEqual(
            light.inkMutedRGB.contrastRatio(against: light.surfaceElevatedRGB),
            4.5,
            "Light muted ink must meet WCAG 2.2 AA 4.5:1 on white elevated surface"
        )

        // Light-tuned energy & status inks (independently darkened for crisp contrast on white)
        XCTAssertGreaterThanOrEqual(
            light.energyBadgeInkRGB.contrastRatio(against: light.surfaceElevatedRGB),
            4.5,
            "Light energy badge ink must meet 4.5:1 on white elevated surface"
        )
        XCTAssertGreaterThanOrEqual(
            light.tactileBadgeInkRGB.contrastRatio(against: light.surfaceElevatedRGB),
            4.5,
            "Light tactile badge ink must meet 4.5:1 on white elevated surface"
        )
        XCTAssertGreaterThanOrEqual(
            light.statusSuccessRGB.contrastRatio(against: light.surfaceElevatedRGB),
            4.5
        )
        XCTAssertGreaterThanOrEqual(
            light.statusWarningRGB.contrastRatio(against: light.surfaceElevatedRGB),
            4.5
        )
        XCTAssertGreaterThanOrEqual(
            light.statusDangerRGB.contrastRatio(against: light.surfaceElevatedRGB),
            4.5
        )
        XCTAssertGreaterThanOrEqual(
            light.inkOnAccentRGB.contrastRatio(against: light.energyMidRGB),
            4.5,
            "Light text on accent must meet 4.5:1 against accent fill"
        )
        XCTAssertGreaterThanOrEqual(
            light.energyMidRGB.contrastRatio(against: light.surfaceElevatedRGB),
            3.0,
            "Light accent focus/outline must meet 3.0:1 against shell surface"
        )
        XCTAssertGreaterThanOrEqual(
            light.energyMidRGB.contrastRatio(against: light.surfaceRaisedRGB),
            3.0,
            "Light accent focus/outline must meet 3.0:1 against input surface"
        )
    }

    // MARK: - Hue-Shifted Ramp & High-Contrast Invariants

    func testHueShiftedRampStopsAreDistinctAndProgressInLuminance() {
        let dark = MacPalette.dark()
        XCTAssertNotEqual(dark.energyBaseRGB, dark.energyMidRGB)
        XCTAssertNotEqual(dark.energyMidRGB, dark.energyTipRGB)
        XCTAssertNotEqual(dark.intersectionCoolRGB, dark.energyMidRGB)

        // In dark mode, energy ramp progresses toward a brighter illuminated tip
        XCTAssertLessThan(dark.energyBaseRGB.relativeLuminance, dark.energyMidRGB.relativeLuminance)
        XCTAssertLessThan(dark.energyMidRGB.relativeLuminance, dark.energyTipRGB.relativeLuminance)
    }

    func testHighContrastBoostsBoundariesAndSecondaryInk() {
        let stdDark = MacPalette.dark(highContrast: false)
        let hcDark = MacPalette.dark(highContrast: true)
        XCTAssertGreaterThan(hcDark.boundaryRGB.a, stdDark.boundaryRGB.a)
        XCTAssertGreaterThan(
            hcDark.inkSecondaryRGB.contrastRatio(against: hcDark.surfaceElevatedRGB),
            stdDark.inkSecondaryRGB.contrastRatio(against: stdDark.surfaceElevatedRGB)
        )

        let stdLight = MacPalette.light(highContrast: false)
        let hcLight = MacPalette.light(highContrast: true)
        XCTAssertGreaterThan(hcLight.boundaryRGB.a, stdLight.boundaryRGB.a)
        XCTAssertGreaterThan(
            hcLight.inkSecondaryRGB.contrastRatio(against: hcLight.surfaceElevatedRGB),
            stdLight.inkSecondaryRGB.contrastRatio(against: stdLight.surfaceElevatedRGB)
        )
    }

    func testReducedMotionSuppressesAnimations() {
        XCTAssertNil(MacMotion.resolve(MacMotion.enter, reduceMotion: true))
        XCTAssertNotNil(MacMotion.resolve(MacMotion.enter, reduceMotion: false))
    }

    @MainActor
    func testRenderMacHostVisualSnapshotsIfRequested() throws {
        guard let outDir = ProcessInfo.processInfo.environment["VPAD_RENDER_MAC_SNAPSHOTS"],
              !outDir.isEmpty else {
            return
        }

        // Prepare a representative Force Proportions + Center 75% configuration to showcase
        // the third-color optical intersection in AreaMappingView, then restore original config.
        let savedConfig = AreaMappingViewModel.shared.config
        defer { AreaMappingViewModel.shared.config = savedConfig }

        var demoConfig = AreaMappingConfiguration()
        demoConfig.mappingMode = .forceProportions
        demoConfig.tabletPortion = MappingRegion.centered(scale: 0.75)
        demoConfig.tabletAspectRatio = 1.6
        AreaMappingViewModel.shared.config = demoConfig

        try renderSnapshot(
            PairingView(previewAddresses: ["192.168.1.42", "usb"], selectedHost: "192.168.1.42"),
            size: NSSize(width: 440, height: 640),
            isDark: true,
            to: "\(outDir)/mac_pairing_dark.png"
        )
        try renderSnapshot(
            PairingView(previewAddresses: ["192.168.1.42", "usb"], selectedHost: "192.168.1.42"),
            size: NSSize(width: 440, height: 640),
            isDark: false,
            to: "\(outDir)/mac_pairing_light.png"
        )
        try renderSnapshot(
            AreaMappingView(),
            size: NSSize(width: 700, height: 760),
            isDark: true,
            to: "\(outDir)/mac_areamapping_dark.png"
        )
        try renderSnapshot(
            AreaMappingView(),
            size: NSSize(width: 700, height: 760),
            isDark: false,
            to: "\(outDir)/mac_areamapping_light.png"
        )
        try renderSnapshot(
            GestureMapView(),
            size: NSSize(width: 760, height: 520),
            isDark: true,
            to: "\(outDir)/mac_gesturemap_dark.png"
        )
        try renderSnapshot(
            GestureMapView(),
            size: NSSize(width: 760, height: 520),
            isDark: false,
            to: "\(outDir)/mac_gesturemap_light.png"
        )
    }

    @MainActor
    private func renderSnapshot<V: View>(
        _ view: V,
        size: NSSize,
        isDark: Bool,
        to outputPath: String
    ) throws {
        let appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.appearance = appearance
        window.isReleasedWhenClosed = false

        let hosted = view
            .environment(\.colorScheme, isDark ? .dark : .light)
            .frame(width: size.width, height: size.height)
        let hostingView = NSHostingView(rootView: hosted)
        hostingView.frame = NSRect(origin: .zero, size: size)
        hostingView.appearance = appearance
        window.contentView = hostingView
        window.layoutIfNeeded()
        hostingView.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        hostingView.layoutSubtreeIfNeeded()

        guard let rep = hostingView.bitmapImageRepForCachingDisplay(in: hostingView.bounds) else {
            window.close()
            XCTFail("Failed to allocate bitmapImageRep for \(outputPath)")
            return
        }
        hostingView.cacheDisplay(in: hostingView.bounds, to: rep)
        window.close()

        guard let png = rep.representation(using: .png, properties: [:]) else {
            XCTFail("Failed to encode PNG for \(outputPath)")
            return
        }
        try png.write(to: URL(fileURLWithPath: outputPath))
    }
}
