import Foundation
import SwiftUI
import VPadProtocol

@MainActor
final class ExpressKeysStore: ObservableObject {
    static let shared = ExpressKeysStore()

    private static let slotsKey = "vpad.expressKeys.slots.v1"
    private static let showTouchRingKey = "vpad.expressKeys.showTouchRing.v1"
    private static let profileOverridesKey = "vpad.expressKeys.profileOverrides.v1"

    @Published var slots: [ExpressKeySlot] {
        didSet { persistSlots() }
    }

    @Published var showTouchRing: Bool {
        didSet { UserDefaults.standard.set(showTouchRing, forKey: Self.showTouchRingKey) }
    }

    @Published var profileOverrides: [String: [UUID]] {
        didSet { persistOverrides() }
    }

    static let defaultSlots: [ExpressKeySlot] = ExpressKeySlot.freshInstallDefaults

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
            let initial = Self.defaultSlots
            self.slots = initial
            if let encoded = try? JSONEncoder().encode(initial) {
                UserDefaults.standard.set(encoded, forKey: Self.slotsKey)
            }
        }

        if UserDefaults.standard.object(forKey: Self.showTouchRingKey) != nil {
            self.showTouchRing = UserDefaults.standard.bool(forKey: Self.showTouchRingKey)
        } else {
            self.showTouchRing = true
        }

        if let overrideData = UserDefaults.standard.data(forKey: Self.profileOverridesKey),
           let decodedOverrides = try? JSONDecoder().decode([String: [UUID]].self, from: overrideData) {
            self.profileOverrides = decodedOverrides
        } else {
            self.profileOverrides = [:]
        }
    }

    func resolvedSlots(for bundleID: String) -> [ExpressKeySlot] {
        ExpressKeysLayoutResolver.resolvedSlots(
            globalSlots: slots,
            profileBundleID: bundleID,
            overrides: profileOverrides
        )
    }

    func hasOverride(for bundleID: String) -> Bool {
        guard bundleID != "*" else { return false }
        return profileOverrides[bundleID] != nil
    }

    func setProfileOverride(_ slotIDs: [UUID]?, for bundleID: String) {
        guard bundleID != "*" else { return }
        if let slotIDs, !slotIDs.isEmpty {
            let validIDs = Set(slots.map(\.id))
            let filtered = slotIDs.filter { validIDs.contains($0) }
            if filtered.isEmpty {
                profileOverrides.removeValue(forKey: bundleID)
            } else {
                profileOverrides[bundleID] = filtered
            }
        } else {
            profileOverrides.removeValue(forKey: bundleID)
        }
    }

    func removeProfileOverride(for bundleID: String) {
        profileOverrides = ExpressKeysLayoutResolver.pruneRemovedProfile(bundleID, from: profileOverrides)
    }

    func pruneOverrides(keepingBundleIDs validIDs: Set<String>) {
        let pruned = profileOverrides.filter { validIDs.contains($0.key) }
        if pruned != profileOverrides {
            profileOverrides = pruned
        }
    }

    @discardableResult
    func ensureSlotPersisted(_ slot: ExpressKeySlot) -> ExpressKeySlot {
        if let existing = slots.first(where: { $0.id == slot.id }) {
            return existing
        }
        slots.append(slot)
        return slot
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
        profileOverrides = ExpressKeysLayoutResolver.pruneRemovedSlot(id, from: profileOverrides)
    }

    func restoreSlot(_ slot: ExpressKeySlot, at index: Int) {
        guard !slots.contains(where: { $0.id == slot.id }) else { return }
        let clamped = min(max(index, 0), slots.count)
        slots.insert(slot, at: clamped)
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
        profileOverrides = [:]
    }

    private func persistSlots() {
        if let data = try? JSONEncoder().encode(slots) {
            UserDefaults.standard.set(data, forKey: Self.slotsKey)
        }
    }

    private func persistOverrides() {
        if let data = try? JSONEncoder().encode(profileOverrides) {
            UserDefaults.standard.set(data, forKey: Self.profileOverridesKey)
        }
    }
}
