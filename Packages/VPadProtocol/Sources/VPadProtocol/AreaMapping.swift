import Foundation
import CoreGraphics

/// Tablet physical orientation (§4.1).
public enum TabletRotation: Int, Sendable, Codable, CaseIterable {
    case rotation0 = 0
    case rotation90 = 90
    case rotation180 = 180
    case rotation270 = 270
}

/// How differing tablet and screen aspect ratios are reconciled (§4.1).
public enum AreaMappingMode: String, Sendable, Codable, CaseIterable {
    /// Full Area Mapping: stretches the active tablet surface across the full target screen rect.
    case fullArea
    /// Force Proportions: preserves a 1:1 physical aspect ratio by cropping excess tablet edges into dead zones.
    case forceProportions
}

/// Which screen space receives absolute digitizer coordinates (§4.1).
public enum ScreenTargetScope: String, Sendable, Codable, CaseIterable {
    /// Maps to the Mac's main display (or fallback display bounds).
    case mainDisplay
    /// Maps across the bounding union of all connected displays.
    case allDisplays
    /// Maps exclusively to `targetDisplayID`.
    case specificDisplay
}

/// Explicit normalized or global-pixel rectangular region (§4.1).
public struct MappingRegion: Sendable, Codable, Equatable, Hashable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public var cgRect: CGRect {
        CGRect(x: CGFloat(x), y: CGFloat(y), width: CGFloat(width), height: CGFloat(height))
    }

    public static func from(cgRect: CGRect) -> MappingRegion {
        MappingRegion(
            x: Double(cgRect.origin.x),
            y: Double(cgRect.origin.y),
            width: Double(cgRect.size.width),
            height: Double(cgRect.size.height)
        )
    }

    /// Creates a centered sub-portion covering `(areaRatio * 100)%` in linear scale along both axes.
    public static func centered(scale: Double) -> MappingRegion? {
        let clamped = min(max(scale, 0.2), 1.0)
        guard clamped < 0.999 else { return nil }
        let offset = (1.0 - clamped) / 2.0
        return MappingRegion(x: offset, y: offset, width: clamped, height: clamped)
    }
}

/// Area mapping configuration for digitizer input mapping (§4.1).
public struct AreaMappingConfiguration: Sendable, Codable, Equatable {
    public var targetDisplayID: UInt32?
    public var customRegion: MappingRegion?
    public var mappingMode: AreaMappingMode
    public var screenScope: ScreenTargetScope
    public var tabletAspectRatio: Double
    /// Optional normalized `[0, 1] × [0, 1]` working sub-region on the tablet surface.
    public var tabletPortion: MappingRegion?
    public var rotation: TabletRotation
    public var isLeftHanded: Bool

    /// Backwards-compatible boolean mirror of `mappingMode == .forceProportions`.
    public var lockAspectRatio: Bool {
        get { mappingMode == .forceProportions }
        set { mappingMode = newValue ? .forceProportions : .fullArea }
    }

    private enum CodingKeys: String, CodingKey {
        case targetDisplayID
        case customRegion
        case mappingMode
        case lockAspectRatio
        case screenScope
        case tabletAspectRatio
        case tabletPortion
        case rotation
        case isLeftHanded
    }

    public init(
        targetDisplayID: UInt32? = nil,
        customRegion: MappingRegion? = nil,
        lockAspectRatio: Bool = false,
        tabletAspectRatio: Double = 4.0 / 3.0,
        rotation: TabletRotation = .rotation0,
        isLeftHanded: Bool = false,
        mappingMode: AreaMappingMode? = nil,
        screenScope: ScreenTargetScope? = nil,
        tabletPortion: MappingRegion? = nil
    ) {
        self.targetDisplayID = targetDisplayID
        self.customRegion = customRegion
        self.mappingMode = mappingMode ?? (lockAspectRatio ? .forceProportions : .fullArea)
        self.screenScope = screenScope ?? (targetDisplayID != nil && targetDisplayID != 0 ? .specificDisplay : .mainDisplay)
        self.tabletAspectRatio = tabletAspectRatio > 0 ? tabletAspectRatio : 4.0 / 3.0
        self.tabletPortion = tabletPortion
        self.rotation = rotation
        self.isLeftHanded = isLeftHanded
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let targetDisplayID = try container.decodeIfPresent(UInt32.self, forKey: .targetDisplayID)
        let customRegion = try container.decodeIfPresent(MappingRegion.self, forKey: .customRegion)
        let decodedMode = try container.decodeIfPresent(AreaMappingMode.self, forKey: .mappingMode)
        let legacyLock = try container.decodeIfPresent(Bool.self, forKey: .lockAspectRatio) ?? false
        let decodedScope = try container.decodeIfPresent(ScreenTargetScope.self, forKey: .screenScope)
        let rawAspect = try container.decodeIfPresent(Double.self, forKey: .tabletAspectRatio) ?? (4.0 / 3.0)
        let tabletPortion = try container.decodeIfPresent(MappingRegion.self, forKey: .tabletPortion)
        let rotation = try container.decodeIfPresent(TabletRotation.self, forKey: .rotation) ?? .rotation0
        let isLeftHanded = try container.decodeIfPresent(Bool.self, forKey: .isLeftHanded) ?? false

        self.targetDisplayID = targetDisplayID
        self.customRegion = customRegion
        self.mappingMode = decodedMode ?? (legacyLock ? .forceProportions : .fullArea)
        self.screenScope = decodedScope ?? (targetDisplayID != nil && targetDisplayID != 0 ? .specificDisplay : .mainDisplay)
        self.tabletAspectRatio = rawAspect > 0 ? rawAspect : (4.0 / 3.0)
        self.tabletPortion = tabletPortion
        self.rotation = rotation
        self.isLeftHanded = isLeftHanded
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(targetDisplayID, forKey: .targetDisplayID)
        try container.encodeIfPresent(customRegion, forKey: .customRegion)
        try container.encode(mappingMode, forKey: .mappingMode)
        try container.encode(lockAspectRatio, forKey: .lockAspectRatio)
        try container.encode(screenScope, forKey: .screenScope)
        try container.encode(tabletAspectRatio, forKey: .tabletAspectRatio)
        try container.encodeIfPresent(tabletPortion, forKey: .tabletPortion)
        try container.encode(rotation, forKey: .rotation)
        try container.encode(isLeftHanded, forKey: .isLeftHanded)
    }

    /// Returns the normalized `[0, 1] × [0, 1]` active working region on the tablet surface.
    /// In `.forceProportions` mode, excess tablet edges are trimmed symmetrically so `1:1` geometry holds.
    public func activeTabletRect(for displayBounds: CGRect) -> CGRect {
        let portion = sanitizedPortion()
        let baseRect = resolvedTargetRect(for: displayBounds)
        guard mappingMode == .forceProportions,
              baseRect.width > 0,
              baseRect.height > 0 else {
            return portion
        }

        let effectiveDegrees = effectiveRotationDegrees()
        let physicalAspect = max(tabletAspectRatio, 0.01) * Double(portion.width / max(portion.height, 0.0001))
        let quarterTurn = effectiveDegrees == 90 || effectiveDegrees == 270
        let rotatedTabletAspect = quarterTurn ? (1.0 / physicalAspect) : physicalAspect
        let screenAspect = Double(baseRect.width / baseRect.height)

        let uFactor: Double
        let vFactor: Double
        if screenAspect > rotatedTabletAspect {
            // Target screen is wider than rotated tablet: trim the screen-vertical tablet axis.
            let ratio = max(min(rotatedTabletAspect / screenAspect, 1.0), 0.05)
            if quarterTurn {
                uFactor = ratio
                vFactor = 1.0
            } else {
                uFactor = 1.0
                vFactor = ratio
            }
        } else {
            // Rotated tablet is wider than target screen: trim the screen-horizontal tablet axis.
            let ratio = max(min(screenAspect / rotatedTabletAspect, 1.0), 0.05)
            if quarterTurn {
                uFactor = 1.0
                vFactor = ratio
            } else {
                uFactor = ratio
                vFactor = 1.0
            }
        }

        let activeW = portion.width * CGFloat(uFactor)
        let activeH = portion.height * CGFloat(vFactor)
        let activeX = portion.minX + (portion.width - activeW) / 2.0
        let activeY = portion.minY + (portion.height - activeH) / 2.0
        return CGRect(x: activeX, y: activeY, width: activeW, height: activeH)
    }

    /// Maps normalized tablet coordinates `(0.0 ... 1.0)` to screen coordinates inside `displayBounds`.
    public func map(normalizedX: Double, normalizedY: Double, displayBounds: CGRect) -> CGPoint {
        guard normalizedX.isFinite, normalizedY.isFinite else {
            return displayBounds.origin
        }

        let clampedX = min(max(normalizedX, 0.0), 1.0)
        let clampedY = min(max(normalizedY, 0.0), 1.0)
        let baseRect = resolvedTargetRect(for: displayBounds)
        guard baseRect.width > 0, baseRect.height > 0 else {
            return displayBounds.origin
        }

        // Remap normalized stylus position from active tablet working region into [0, 1] x [0, 1].
        let activeRect = activeTabletRect(for: displayBounds)
        let u = min(max((clampedX - Double(activeRect.minX)) / Double(max(activeRect.width, 0.0001)), 0.0), 1.0)
        let v = min(max((clampedY - Double(activeRect.minY)) / Double(max(activeRect.height, 0.0001)), 0.0), 1.0)

        // Apply rotation + left-handed flip to active normalized coordinates.
        let rotX: Double
        let rotY: Double
        switch effectiveRotationDegrees() {
        case 90:
            rotX = 1.0 - v
            rotY = u
        case 180:
            rotX = 1.0 - u
            rotY = 1.0 - v
        case 270:
            rotX = v
            rotY = 1.0 - u
        default:
            rotX = u
            rotY = v
        }

        let screenX = baseRect.origin.x + CGFloat(rotX) * max(baseRect.width - 1.0, 1.0)
        let screenY = baseRect.origin.y + CGFloat(rotY) * max(baseRect.height - 1.0, 1.0)

        let clampedScreenX = min(max(screenX, displayBounds.minX), max(displayBounds.maxX - 1.0, displayBounds.minX))
        let clampedScreenY = min(max(screenY, displayBounds.minY), max(displayBounds.maxY - 1.0, displayBounds.minY))
        return CGPoint(x: clampedScreenX, y: clampedScreenY)
    }

    public var effectiveOrientationDegrees: Int {
        effectiveRotationDegrees()
    }

    public func effectiveAreaPercentage(for displayBounds: CGRect) -> Int {
        let rect = activeTabletRect(for: displayBounds)
        return Int((rect.width * rect.height * 100.0).rounded())
    }

    public func isAspectCropped(for displayBounds: CGRect) -> Bool {
        guard mappingMode == .forceProportions else { return false }
        let portion = sanitizedPortion()
        let effective = activeTabletRect(for: displayBounds)
        return abs(effective.width - portion.width) > 0.008
            || abs(effective.height - portion.height) > 0.008
    }

    private func effectiveRotationDegrees() -> Int {
        var degrees = rotation.rawValue
        if isLeftHanded {
            degrees = (degrees + 180) % 360
        }
        return degrees
    }

    private func resolvedTargetRect(for displayBounds: CGRect) -> CGRect {
        if let custom = customRegion?.cgRect, custom.width > 0, custom.height > 0 {
            return custom
        }
        return displayBounds
    }

    private func sanitizedPortion() -> CGRect {
        guard let raw = tabletPortion?.cgRect,
              raw.width > 0.05,
              raw.height > 0.05 else {
            return CGRect(x: 0, y: 0, width: 1, height: 1)
        }
        let minX = min(max(raw.origin.x, 0.0), 0.95)
        let minY = min(max(raw.origin.y, 0.0), 0.95)
        let maxW = min(max(raw.width, 0.05), 1.0 - minX)
        let maxH = min(max(raw.height, 0.05), 1.0 - minY)
        return CGRect(x: minX, y: minY, width: maxW, height: maxH)
    }
}

public enum MappingCornerPoint: String, CaseIterable, Sendable, Identifiable {
    case topLeft
    case topRight
    case center
    case bottomLeft
    case bottomRight

    public var id: String { rawValue }

    public var shortLabel: String {
        switch self {
        case .topLeft: return "TL"
        case .topRight: return "TR"
        case .center: return "Center"
        case .bottomLeft: return "BL"
        case .bottomRight: return "BR"
        }
    }

    public var accessibilityLabel: String {
        switch self {
        case .topLeft: return "Top Left"
        case .topRight: return "Top Right"
        case .center: return "Center"
        case .bottomLeft: return "Bottom Left"
        case .bottomRight: return "Bottom Right"
        }
    }

    public func normalizedPoint(in activeRect: CGRect) -> CGPoint {
        switch self {
        case .topLeft:
            return CGPoint(x: activeRect.minX, y: activeRect.minY)
        case .topRight:
            return CGPoint(x: activeRect.maxX, y: activeRect.minY)
        case .center:
            return CGPoint(x: activeRect.midX, y: activeRect.midY)
        case .bottomLeft:
            return CGPoint(x: activeRect.minX, y: activeRect.maxY)
        case .bottomRight:
            return CGPoint(x: activeRect.maxX, y: activeRect.maxY)
        }
    }
}
