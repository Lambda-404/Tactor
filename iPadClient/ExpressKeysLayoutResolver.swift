import Foundation
import VPadProtocol

enum ExpressKeyKind: Codable, Equatable, Hashable, Sendable {
    /// Hold-to-press modifier flag (Cmd, Shift, Opt, Ctrl, or Space pan).
    case modifier(UInt16)
    /// Tap-to-fire shortcut, system action, tool toggle, or macro.
    case action(Action)

    var isHoldModifier: Bool {
        if case .modifier = self { return true }
        return false
    }
}

struct ExpressKeySlot: Identifiable, Codable, Equatable, Hashable, Sendable {
    var id: UUID
    var label: String
    var symbol: String?
    var kind: ExpressKeyKind

    init(
        id: UUID = UUID(),
        label: String,
        symbol: String? = nil,
        kind: ExpressKeyKind
    ) {
        self.id = id
        self.label = label
        self.symbol = symbol
        self.kind = kind
    }

    var subtitle: String {
        switch kind {
        case .modifier(let raw):
            let mask = ModifierMask(rawValue: raw)
            if mask == .command { return "Hold Modifier · Command" }
            if mask == .shift { return "Hold Modifier · Shift" }
            if mask == .option { return "Hold Modifier · Option" }
            if mask == .control { return "Hold Modifier · Control" }
            if mask == .space { return "Hold Modifier · Space Pan" }
            return "Hold Modifier"
        case .action(let action):
            return action.title
        }
    }

    // Deterministic stable UUIDs for built-in defaults & presets so per-profile
    // overrides can reference them reliably across launches.
    static let cmdID = UUID(uuidString: "A1000001-0000-4000-8000-000000000001")!
    static let shiftID = UUID(uuidString: "A1000001-0000-4000-8000-000000000002")!
    static let optionID = UUID(uuidString: "A1000001-0000-4000-8000-000000000003")!
    static let controlID = UUID(uuidString: "A1000001-0000-4000-8000-000000000004")!
    static let spaceID = UUID(uuidString: "A1000001-0000-4000-8000-000000000005")!
    static let undoID = UUID(uuidString: "A1000001-0000-4000-8000-000000000006")!
    static let redoID = UUID(uuidString: "A1000001-0000-4000-8000-000000000007")!
    static let brushID = UUID(uuidString: "A1000001-0000-4000-8000-000000000008")!
    static let eraserID = UUID(uuidString: "A1000001-0000-4000-8000-000000000009")!

    /// Fresh-installation visible defaults: Command, Shift, Option, and Undo.
    static let freshInstallDefaults: [ExpressKeySlot] = [
        ExpressKeySlot(id: cmdID, label: "Cmd", symbol: "command", kind: .modifier(ModifierMask.command.rawValue)),
        ExpressKeySlot(id: shiftID, label: "Shift", symbol: "shift", kind: .modifier(ModifierMask.shift.rawValue)),
        ExpressKeySlot(id: optionID, label: "Opt", symbol: "option", kind: .modifier(ModifierMask.option.rawValue)),
        ExpressKeySlot(
            id: undoID,
            label: "Undo",
            symbol: "arrow.uturn.backward",
            kind: .action(.key(KeyCombo(keyCode: VPadKeycode.z, modifiers: ModifierMask.command.rawValue)))
        )
    ]

    /// Additional built-in presets available in the shortcut editor.
    static let presetCatalog: [ExpressKeySlot] = [
        freshInstallDefaults[0],
        freshInstallDefaults[1],
        freshInstallDefaults[2],
        ExpressKeySlot(id: controlID, label: "Ctrl", symbol: "control", kind: .modifier(ModifierMask.control.rawValue)),
        ExpressKeySlot(id: spaceID, label: "Space", symbol: nil, kind: .modifier(ModifierMask.space.rawValue)),
        freshInstallDefaults[3],
        ExpressKeySlot(
            id: redoID,
            label: "Redo",
            symbol: "arrow.uturn.forward",
            kind: .action(.key(KeyCombo(
                keyCode: VPadKeycode.z,
                modifiers: ModifierMask.command.rawValue | ModifierMask.shift.rawValue
            )))
        ),
        ExpressKeySlot(id: brushID, label: "Brush", symbol: "paintbrush.pointed", kind: .action(.toggleTool("brush"))),
        ExpressKeySlot(id: eraserID, label: "Eraser", symbol: "eraser", kind: .action(.toggleTool("eraser")))
    ]
}

enum ExpressKeysLayoutResolver {
    static func resolvedSlots(
        globalSlots: [ExpressKeySlot],
        profileBundleID: String,
        overrides: [String: [UUID]]
    ) -> [ExpressKeySlot] {
        guard profileBundleID != "*",
              let orderedIDs = overrides[profileBundleID],
              !orderedIDs.isEmpty else {
            return globalSlots
        }

        var byID: [UUID: ExpressKeySlot] = [:]
        for slot in globalSlots {
            byID[slot.id] = slot
        }

        let resolved = orderedIDs.compactMap { byID[$0] }
        return resolved.isEmpty ? globalSlots : resolved
    }

    static func pruneRemovedSlot(
        _ id: UUID,
        from overrides: [String: [UUID]]
    ) -> [String: [UUID]] {
        var next: [String: [UUID]] = [:]
        for (bundleID, ids) in overrides {
            let filtered = ids.filter { $0 != id }
            if !filtered.isEmpty {
                next[bundleID] = filtered
            }
        }
        return next
    }

    static func pruneRemovedProfile(
        _ bundleID: String,
        from overrides: [String: [UUID]]
    ) -> [String: [UUID]] {
        var next = overrides
        next.removeValue(forKey: bundleID)
        return next
    }
}
