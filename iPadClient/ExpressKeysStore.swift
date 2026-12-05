import Foundation
import SwiftUI
import VPadProtocol

enum ExpressKeyKind: Codable, Equatable, Hashable {
    /// Hold-to-press modifier flag (Cmd, Shift, Opt, Ctrl, or Space pan).
    case modifier(UInt16)
    /// Tap-to-fire shortcut, system action, tool toggle, or macro.
    case action(Action)

    var isHoldModifier: Bool {
        if case .modifier = self { return true }
        return false
    }
}

struct ExpressKeySlot: Identifiable, Codable, Equatable, Hashable {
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
}

@MainActor
final class ExpressKeysStore: ObservableObject {
    static let shared = ExpressKeysStore()

    private static let slotsKey = "vpad.expressKeys.slots.v1"
    private static let showTouchRingKey = "vpad.expressKeys.showTouchRing.v1"

    @Published var slots: [ExpressKeySlot] {
        didSet { persistSlots() }
    }

    @Published var showTouchRing: Bool {
        didSet { UserDefaults.standard.set(showTouchRing, forKey: Self.showTouchRingKey) }
    }

    static let defaultSlots: [ExpressKeySlot] = [
        ExpressKeySlot(label: "Cmd", symbol: "command", kind: .modifier(ModifierMask.command.rawValue)),
        ExpressKeySlot(label: "Shift", symbol: "shift", kind: .modifier(ModifierMask.shift.rawValue)),
        ExpressKeySlot(label: "Opt", symbol: "option", kind: .modifier(ModifierMask.option.rawValue)),
        ExpressKeySlot(label: "Ctrl", symbol: "control", kind: .modifier(ModifierMask.control.rawValue)),
        ExpressKeySlot(label: "Space", symbol: nil, kind: .modifier(ModifierMask.space.rawValue)),
        ExpressKeySlot(
            label: "Undo",
            symbol: "arrow.uturn.backward",
            kind: .action(.key(KeyCombo(keyCode: VPadKeycode.z, modifiers: ModifierMask.command.rawValue)))
        ),
        ExpressKeySlot(
            label: "Redo",
            symbol: "arrow.uturn.forward",
            kind: .action(.key(KeyCombo(
                keyCode: VPadKeycode.z,
                modifiers: ModifierMask.command.rawValue | ModifierMask.shift.rawValue
            )))
        )
    ]

    static let modifierChoices: [(title: String, symbol: String?, mask: ModifierMask)] = [
        ("Command", "command", .command),
        ("Shift", "shift", .shift),
        ("Option", "option", .option),
        ("Control", "control", .control),
        ("Space (Pan)", nil, .space)
    ]

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.slotsKey),
           let decoded = try? JSONDecoder().decode([ExpressKeySlot].self, from: data),
           !decoded.isEmpty {
            self.slots = decoded
        } else {
            self.slots = Self.defaultSlots
        }

        if UserDefaults.standard.object(forKey: Self.showTouchRingKey) != nil {
            self.showTouchRing = UserDefaults.standard.bool(forKey: Self.showTouchRingKey)
        } else {
            self.showTouchRing = true
        }
    }

    func addSlot(_ slot: ExpressKeySlot) {
        slots.append(slot)
    }

    func updateSlot(_ slot: ExpressKeySlot) {
        guard let index = slots.firstIndex(where: { $0.id == slot.id }) else {
            slots.append(slot)
            return
        }
        slots[index] = slot
    }

    func deleteSlot(id: UUID) {
        slots.removeAll { $0.id == id }
    }

    func moveSlot(id: UUID, direction: Int) {
        guard let index = slots.firstIndex(where: { $0.id == id }) else { return }
        let target = index + direction
        guard target >= 0, target < slots.count else { return }
        slots.swapAt(index, target)
    }

    func resetDefaults() {
        slots = Self.defaultSlots
        showTouchRing = true
    }

    private func persistSlots() {
        if let data = try? JSONEncoder().encode(slots) {
            UserDefaults.standard.set(data, forKey: Self.slotsKey)
        }
    }
}
