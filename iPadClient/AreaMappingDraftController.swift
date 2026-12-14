import CoreGraphics
import Foundation
import VPadProtocol

enum ExternalMappingChangeNotice: Equatable, Sendable {
    case profileChanged(fromName: String, toName: String)
    case macChanged(fromName: String?, toName: String?)
    case displayTopologyChanged(missingDisplayID: UInt32?)
    case remoteMappingUpdated

    var message: String {
        switch self {
        case .profileChanged(let fromName, let toName):
            return "Active profile changed from \(fromName) to \(toName). Your edits are kept for \(fromName)."
        case .macChanged(_, let toName):
            let name = toName ?? "another Mac"
            return "Connected Mac changed to \(name). Your draft edits were preserved."
        case .displayTopologyChanged:
            return "The selected Mac display disconnected. Choose another target or Main Display before tapping Done."
        case .remoteMappingUpdated:
            return "Mapping changed on your Mac while you were editing."
        }
    }
}

struct AreaMappingDraftState: Equatable, Sendable {
    var targetProfileBundleID: String
    var targetProfileName: String
    var connectedMacName: String?
    var committed: AreaMappingConfiguration
    var draft: AreaMappingConfiguration
    var availableDisplays: [DisplayDescriptor]
    var fallbackDisplaySize: CGSize
    var hasLocalEdits: Bool = false
    var externalNotice: ExternalMappingChangeNotice? = nil

    init(
        targetProfileBundleID: String,
        targetProfileName: String,
        connectedMacName: String?,
        liveMapping: AreaMappingConfiguration,
        availableDisplays: [DisplayDescriptor],
        fallbackDisplaySize: CGSize
    ) {
        self.targetProfileBundleID = targetProfileBundleID
        self.targetProfileName = targetProfileName
        self.connectedMacName = connectedMacName
        self.committed = liveMapping
        self.draft = liveMapping
        self.availableDisplays = availableDisplays
        self.fallbackDisplaySize = fallbackDisplaySize
    }

    mutating func edit(_ mutate: (inout AreaMappingConfiguration) -> Void) {
        mutate(&draft)
        hasLocalEdits = true
    }

    mutating func handleExternalSync(
        liveMapping: AreaMappingConfiguration,
        profileBundleID: String,
        profileName: String,
        connectedMacName: String?,
        displays: [DisplayDescriptor],
        fallbackDisplaySize: CGSize
    ) {
        let previousProfileID = targetProfileBundleID
        let previousProfileName = targetProfileName
        let previousMac = self.connectedMacName
        let previousCommitted = committed

        self.availableDisplays = displays
        self.fallbackDisplaySize = fallbackDisplaySize
        self.committed = liveMapping

        if !hasLocalEdits {
            self.targetProfileBundleID = profileBundleID
            self.targetProfileName = profileName
            self.connectedMacName = connectedMacName
            self.draft = liveMapping
            self.externalNotice = nil
            return
        }

        if draft.screenScope == .specificDisplay,
           let targetID = draft.targetDisplayID,
           !displays.isEmpty,
           !displays.contains(where: { $0.displayID == targetID }) {
            self.externalNotice = .displayTopologyChanged(missingDisplayID: targetID)
        } else if connectedMacName != previousMac {
            self.externalNotice = .macChanged(fromName: previousMac, toName: connectedMacName)
        } else if profileBundleID != previousProfileID {
            self.externalNotice = .profileChanged(fromName: previousProfileName, toName: profileName)
        } else if liveMapping != previousCommitted {
            self.externalNotice = .remoteMappingUpdated
        }
    }

    mutating func reloadFromLive(
        profileBundleID: String,
        profileName: String,
        connectedMacName: String?
    ) {
        self.targetProfileBundleID = profileBundleID
        self.targetProfileName = profileName
        self.connectedMacName = connectedMacName
        self.draft = committed
        self.hasLocalEdits = false
        self.externalNotice = nil
    }

    mutating func applyDisconnectedDisplayFallback() {
        draft.screenScope = .mainDisplay
        draft.targetDisplayID = nil
        if let custom = draft.customRegion {
            let bounds = resolvedTargetBounds(for: draft)
            if custom.cgRect.intersection(bounds).isEmpty || custom.width < 20 || custom.height < 20 {
                draft.customRegion = nil
            }
        }
        hasLocalEdits = true
        if case .displayTopologyChanged = externalNotice {
            externalNotice = nil
        }
    }

    var validationError: String? {
        if draft.screenScope == .specificDisplay {
            guard let targetID = draft.targetDisplayID else {
                return "Choose a target display before saving."
            }
            if !availableDisplays.isEmpty && !availableDisplays.contains(where: { $0.displayID == targetID }) {
                return "Selected display is disconnected. Choose Main Display or another connected display."
            }
        }

        if let custom = draft.customRegion {
            guard custom.width.isFinite, custom.height.isFinite,
                  custom.x.isFinite, custom.y.isFinite,
                  custom.width >= 20, custom.height >= 20 else {
                return "Custom screen region must be at least 20 × 20 pixels."
            }
            let targetBounds = resolvedTargetBounds(for: draft)
            if custom.cgRect.intersection(targetBounds).isEmpty {
                return "Custom screen region falls outside the selected display."
            }
        }
        return nil
    }

    func resolvedTargetBounds(for mapping: AreaMappingConfiguration) -> CGRect {
        switch mapping.screenScope {
        case .allDisplays:
            if !availableDisplays.isEmpty {
                var union = CGRect.null
                for d in availableDisplays {
                    let rect = d.frame.cgRect
                    if rect.width > 0 && rect.height > 0 {
                        union = union.isNull ? rect : union.union(rect)
                    }
                }
                if !union.isNull && union.width > 0 && union.height > 0 {
                    return union
                }
            }
            return CGRect(origin: .zero, size: fallbackDisplaySize)
        case .specificDisplay:
            if let id = mapping.targetDisplayID,
               let match = availableDisplays.first(where: { $0.displayID == id }) {
                return match.frame.cgRect
            }
            if let main = availableDisplays.first(where: { $0.isMain }) {
                return main.frame.cgRect
            }
            return CGRect(origin: .zero, size: fallbackDisplaySize)
        case .mainDisplay:
            if let main = availableDisplays.first(where: { $0.isMain }) {
                return main.frame.cgRect
            }
            return CGRect(origin: .zero, size: fallbackDisplaySize)
        }
    }

    func normalizedForCommit(canvasAspectRatio: Double) -> AreaMappingConfiguration? {
        guard validationError == nil else { return nil }
        var output = draft
        output.tabletAspectRatio = canvasAspectRatio > 0 ? canvasAspectRatio : output.tabletAspectRatio
        if let portion = output.tabletPortion,
           portion.x <= 0.01 && portion.y <= 0.01 && portion.width >= 0.99 && portion.height >= 0.99 {
            output.tabletPortion = nil
        }
        return output
    }
}
