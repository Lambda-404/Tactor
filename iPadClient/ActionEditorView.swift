import SwiftUI
import VPadProtocol

struct MacVirtualKey: Identifiable, Hashable, Sendable {
    let keyCode: UInt16
    let label: String

    var id: UInt16 { keyCode }

    static let catalog: [MacVirtualKey] = [
        MacVirtualKey(keyCode: 49, label: "Space"),
        MacVirtualKey(keyCode: 36, label: "Return"),
        MacVirtualKey(keyCode: 48, label: "Tab"),
        MacVirtualKey(keyCode: 53, label: "Escape"),
        MacVirtualKey(keyCode: 51, label: "Delete"),
        MacVirtualKey(keyCode: 0, label: "A"),
        MacVirtualKey(keyCode: 11, label: "B"),
        MacVirtualKey(keyCode: 8, label: "C"),
        MacVirtualKey(keyCode: 2, label: "D"),
        MacVirtualKey(keyCode: 14, label: "E"),
        MacVirtualKey(keyCode: 3, label: "F"),
        MacVirtualKey(keyCode: 5, label: "G"),
        MacVirtualKey(keyCode: 4, label: "H"),
        MacVirtualKey(keyCode: 34, label: "I"),
        MacVirtualKey(keyCode: 38, label: "J"),
        MacVirtualKey(keyCode: 40, label: "K"),
        MacVirtualKey(keyCode: 37, label: "L"),
        MacVirtualKey(keyCode: 46, label: "M"),
        MacVirtualKey(keyCode: 45, label: "N"),
        MacVirtualKey(keyCode: 31, label: "O"),
        MacVirtualKey(keyCode: 35, label: "P"),
        MacVirtualKey(keyCode: 12, label: "Q"),
        MacVirtualKey(keyCode: 15, label: "R"),
        MacVirtualKey(keyCode: 1, label: "S"),
        MacVirtualKey(keyCode: 17, label: "T"),
        MacVirtualKey(keyCode: 32, label: "U"),
        MacVirtualKey(keyCode: 9, label: "V"),
        MacVirtualKey(keyCode: 13, label: "W"),
        MacVirtualKey(keyCode: 7, label: "X"),
        MacVirtualKey(keyCode: 16, label: "Y"),
        MacVirtualKey(keyCode: 6, label: "Z"),
        MacVirtualKey(keyCode: 29, label: "0"),
        MacVirtualKey(keyCode: 18, label: "1"),
        MacVirtualKey(keyCode: 19, label: "2"),
        MacVirtualKey(keyCode: 20, label: "3"),
        MacVirtualKey(keyCode: 21, label: "4"),
        MacVirtualKey(keyCode: 23, label: "5"),
        MacVirtualKey(keyCode: 22, label: "6"),
        MacVirtualKey(keyCode: 26, label: "7"),
        MacVirtualKey(keyCode: 28, label: "8"),
        MacVirtualKey(keyCode: 25, label: "9"),
        MacVirtualKey(keyCode: 33, label: "["),
        MacVirtualKey(keyCode: 30, label: "]"),
        MacVirtualKey(keyCode: 27, label: "-"),
        MacVirtualKey(keyCode: 24, label: "="),
        MacVirtualKey(keyCode: 123, label: "Left Arrow"),
        MacVirtualKey(keyCode: 124, label: "Right Arrow"),
        MacVirtualKey(keyCode: 125, label: "Down Arrow"),
        MacVirtualKey(keyCode: 126, label: "Up Arrow"),
        MacVirtualKey(keyCode: 122, label: "F1"),
        MacVirtualKey(keyCode: 120, label: "F2"),
        MacVirtualKey(keyCode: 99, label: "F3"),
        MacVirtualKey(keyCode: 118, label: "F4"),
        MacVirtualKey(keyCode: 96, label: "F5"),
        MacVirtualKey(keyCode: 97, label: "F6"),
        MacVirtualKey(keyCode: 98, label: "F7"),
        MacVirtualKey(keyCode: 100, label: "F8"),
        MacVirtualKey(keyCode: 101, label: "F9"),
        MacVirtualKey(keyCode: 109, label: "F10"),
        MacVirtualKey(keyCode: 103, label: "F11"),
        MacVirtualKey(keyCode: 111, label: "F12")
    ]

    static func label(for keyCode: UInt16) -> String {
        catalog.first(where: { $0.keyCode == keyCode })?.label ?? "Key \(keyCode)"
    }
}

enum ActionDisplayFormatter {
    static func describe(_ action: Action) -> String {
        switch action {
        case .key(let combo):
            return describe(keyCode: combo.keyCode, modifiers: combo.modifiers)
        case .systemAction(let sys):
            return sys.displayName
        case .toggleTool(let tool):
            return "Tool: \(tool.capitalized)"
        case .macro(let steps):
            return "Macro · \(steps.count) step\(steps.count == 1 ? "" : "s")"
        }
    }

    static func describe(keyCode: UInt16, modifiers: UInt16) -> String {
        var prefix = ""
        if modifiers & ModifierMask.control.rawValue != 0 { prefix += "⌃" }
        if modifiers & ModifierMask.option.rawValue != 0 { prefix += "⌥" }
        if modifiers & ModifierMask.shift.rawValue != 0 { prefix += "⇧" }
        if modifiers & ModifierMask.command.rawValue != 0 { prefix += "⌘" }
        return prefix + MacVirtualKey.label(for: keyCode)
    }

    static func describe(_ step: MacroStep) -> String {
        switch step {
        case .keyDown(let code, let mods):
            return "Key Down · \(describe(keyCode: code, modifiers: mods))"
        case .keyUp(let code):
            return "Key Up · \(MacVirtualKey.label(for: code))"
        case .delayMs(let ms):
            return "Delay · \(ms) ms"
        }
    }
}

private enum ActionKindSelection: String, CaseIterable, Identifiable {
    case key
    case system
    case tool
    case macro

    var id: String { rawValue }

    var title: String {
        switch self {
        case .key: return "Key"
        case .system: return "System"
        case .tool: return "Tool"
        case .macro: return "Macro"
        }
    }
}

struct ActionEditorSheet: View {
    let title: String
    var embeddedInNavigation: Bool = false
    var isRemoteInputAllowed: Bool = true
    var isSqueezeBinding: Bool = false
    let onTest: ((Action) -> Void)?
    let onSave: (Action) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    @State private var kind: ActionKindSelection
    @State private var keyCode: UInt16
    @State private var modifiers: UInt16
    @State private var systemAction: SystemAction
    @State private var toolName: String
    @State private var macroSteps: [MacroStep]
    @State private var isRecordingShortcut = false
    @State private var showRawKeycode = false

    @State private var macroKeyCode: UInt16 = 6 // Z
    @State private var macroModifiers: UInt16 = ModifierMask.command.rawValue
    @State private var macroDelayMs: UInt32 = 50

    private var palette: TactorPalette {
        TactorPalette.resolved(for: colorScheme, contrast: colorSchemeContrast)
    }

    init(
        title: String,
        initialAction: Action,
        embeddedInNavigation: Bool = false,
        isRemoteInputAllowed: Bool = true,
        isSqueezeBinding: Bool = false,
        onTest: ((Action) -> Void)? = nil,
        onSave: @escaping (Action) -> Void
    ) {
        self.title = title
        self.embeddedInNavigation = embeddedInNavigation
        self.isRemoteInputAllowed = isRemoteInputAllowed
        self.isSqueezeBinding = isSqueezeBinding
        self.onTest = onTest
        self.onSave = onSave

        switch initialAction {
        case .key(let combo):
            _kind = State(initialValue: .key)
            _keyCode = State(initialValue: combo.keyCode)
            _modifiers = State(initialValue: combo.modifiers)
            _systemAction = State(initialValue: .missionControl)
            _toolName = State(initialValue: "eraser")
            _macroSteps = State(initialValue: [])
        case .systemAction(let sys):
            _kind = State(initialValue: .system)
            _keyCode = State(initialValue: 49)
            _modifiers = State(initialValue: 0)
            _systemAction = State(initialValue: sys)
            _toolName = State(initialValue: "eraser")
            _macroSteps = State(initialValue: [])
        case .toggleTool(let tool):
            _kind = State(initialValue: .tool)
            _keyCode = State(initialValue: 49)
            _modifiers = State(initialValue: 0)
            _systemAction = State(initialValue: .missionControl)
            _toolName = State(initialValue: tool.lowercased() == "brush" ? "brush" : "eraser")
            _macroSteps = State(initialValue: [])
        case .macro(let steps):
            _kind = State(initialValue: .macro)
            _keyCode = State(initialValue: 49)
            _modifiers = State(initialValue: 0)
            _systemAction = State(initialValue: .missionControl)
            _toolName = State(initialValue: "eraser")
            _macroSteps = State(initialValue: steps)
        }
    }

    private var builtAction: Action {
        switch kind {
        case .key:
            return .key(KeyCombo(keyCode: keyCode, modifiers: modifiers))
        case .system:
            return .systemAction(systemAction)
        case .tool:
            return .toggleTool(toolName)
        case .macro:
            return .macro(macroSteps)
        }
    }

    private var canSave: Bool {
        if kind == .macro {
            return !macroSteps.isEmpty
        }
        return true
    }

    private var hasDestructiveSqueezeRisk: Bool {
        guard isSqueezeBinding, kind == .key else { return false }
        let hasCmd = (modifiers & ModifierMask.command.rawValue) != 0
        guard hasCmd else { return false }
        return keyCode == 12 || keyCode == 13 || keyCode == 51 // Cmd+Q, Cmd+W, Cmd+Delete
    }

    var body: some View {
        Group {
            if embeddedInNavigation {
                VStack(spacing: 0) {
                    WorkspaceHeaderBar(
                        title: title,
                        showBack: true,
                        onBack: { dismiss() }
                    ) {
                        saveButton
                    }
                    editorContent
                }
            } else {
                NavigationStack {
                    editorContent
                        .navigationTitle(title)
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Cancel") { dismiss() }
                            }
                            ToolbarItem(placement: .confirmationAction) {
                                saveButton
                            }
                        }
                }
            }
        }
        .onDisappear {
            isRecordingShortcut = false
        }
    }

    private var saveButton: some View {
        Button("Save") {
            onSave(builtAction)
            dismiss()
        }
        .fontWeight(.semibold)
        .foregroundStyle(canSave ? palette.energyBadgeInk : palette.inkMuted)
        .disabled(!canSave)
    }

    private var editorContent: some View {
        ZStack {
            palette.canvasChassis.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HardwarePanelCard(title: "Action Type") {
                        HStack(spacing: 4) {
                            ForEach(ActionKindSelection.allCases) { item in
                                let selected = kind == item
                                HardwareKeycapButton(isActive: selected, cornerRadius: 9) {
                                    kind = item
                                } label: {
                                    Text(item.title)
                                        .font(.system(size: 12.5, weight: .semibold))
                                        .foregroundStyle(selected ? palette.energyBadgeInk : palette.inkPrimary)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 7)
                                }
                            }
                        }
                    }

                    switch kind {
                    case .key:
                        keySection
                    case .system:
                        systemSection
                    case .tool:
                        toolSection
                    case .macro:
                        macroSection
                    }

                    if hasDestructiveSqueezeRisk {
                        HardwarePanelCard {
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(palette.statusWarning)
                                    .padding(.top, 1)
                                Text("\(ActionDisplayFormatter.describe(keyCode: keyCode, modifiers: modifiers)) is destructive. Accidental squeezes while drawing could close documents or quit apps.")
                                    .font(.caption)
                                    .foregroundStyle(palette.inkPrimary)
                            }
                        }
                    }

                    HardwarePanelCard(title: "Preview", badge: ActionDisplayFormatter.describe(builtAction)) {
                        if let onTest {
                            let testAllowed = canSave && isRemoteInputAllowed
                            HardwareKeycapButton(isActive: testAllowed, accent: palette.statusSuccess, cornerRadius: 10) {
                                onTest(builtAction)
                            } label: {
                                HStack {
                                    HardwareLED(color: palette.statusSuccess, isLit: testAllowed)
                                    Text("Test Action on Mac")
                                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                                        .foregroundStyle(testAllowed ? palette.inkPrimary : palette.inkMuted)
                                    Spacer()
                                    Image(systemName: "play.fill")
                                        .font(.system(size: 11))
                                        .foregroundStyle(testAllowed ? palette.statusSuccess : palette.inkMuted)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                            }
                            .disabled(!testAllowed)

                            if !isRemoteInputAllowed {
                                Text("Connect to your Mac and allow Accessibility to test actions live.")
                                    .font(.caption)
                                    .foregroundStyle(palette.inkSecondary)
                            }
                        }
                    }
                }
                .padding(16)
            }
        }
    }

    private var keySection: some View {
        let previewLabel = ActionDisplayFormatter.describe(keyCode: keyCode, modifiers: modifiers)

        return HardwarePanelCard(title: "Key Shortcut", badge: previewLabel) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Text(previewLabel)
                        .font(.system(size: 18, weight: .bold, design: .monospaced))
                        .foregroundStyle(palette.energyBadgeInk)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .tactorSurface(.recessed, cornerRadius: 9)

                    Spacer()

                    HardwareKeycapButton(isActive: isRecordingShortcut, ramp: .warmTactile, cornerRadius: 9) {
                        isRecordingShortcut.toggle()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: isRecordingShortcut ? "keyboard.badge.ellipsis" : "keyboard")
                            Text(isRecordingShortcut ? "Press Key…" : "Record Shortcut")
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isRecordingShortcut ? palette.tactileBadgeInk : palette.inkPrimary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                    }
                }

                if isRecordingShortcut {
                    HardwareShortcutCaptureRepresentable { capturedCode, capturedMods in
                        keyCode = capturedCode
                        modifiers = capturedMods
                        isRecordingShortcut = false
                    }
                    .frame(height: 1)
                    .allowsHitTesting(false)

                    Text("Press a shortcut on a connected hardware keyboard, or pick a key below.")
                        .font(.caption)
                        .foregroundStyle(palette.tactileBadgeInk)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        quickShortcutChip(label: "⌘Z Undo", code: 6, mods: ModifierMask.command.rawValue)
                        quickShortcutChip(label: "⇧⌘Z Redo", code: 6, mods: ModifierMask.command.rawValue | ModifierMask.shift.rawValue)
                        quickShortcutChip(label: "Space", code: 49, mods: 0)
                        quickShortcutChip(label: "B Brush", code: 11, mods: 0)
                        quickShortcutChip(label: "E Eraser", code: 14, mods: 0)
                        quickShortcutChip(label: "Esc", code: 53, mods: 0)
                        quickShortcutChip(label: "Tab", code: 48, mods: 0)
                    }
                }
            }

            HardwareDivider()

            HStack {
                Text("Key")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
                Picker("Key", selection: $keyCode) {
                    ForEach(MacVirtualKey.catalog) { entry in
                        Text(entry.label).tag(entry.keyCode)
                    }
                    if !MacVirtualKey.catalog.contains(where: { $0.keyCode == keyCode }) {
                        Text("Custom (\(keyCode))").tag(keyCode)
                    }
                }
                .tint(palette.energyMid)
            }

            HardwareDivider()
            Text("Modifiers")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(palette.inkSecondary)
            modifierToggles(binding: $modifiers)

            HardwareDivider()

            DisclosureGroup("Advanced: Raw Keycode", isExpanded: $showRawKeycode) {
                HStack {
                    Text("macOS Keycode")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(palette.inkSecondary)
                    Spacer()
                    Stepper("\(keyCode)", value: $keyCode, in: 0...127)
                        .font(.system(size: 13, weight: .semibold, design: .monospaced))
                        .foregroundStyle(palette.inkPrimary)
                        .fixedSize()
                }
                .padding(.top, 6)
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(palette.inkSecondary)
            .tint(palette.energyBadgeInk)
        }
    }

    private func quickShortcutChip(label: String, code: UInt16, mods: UInt16) -> some View {
        let selected = keyCode == code && modifiers == mods
        return HardwareKeycapButton(isActive: selected, cornerRadius: 8) {
            keyCode = code
            modifiers = mods
            isRecordingShortcut = false
        } label: {
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(selected ? palette.energyBadgeInk : palette.inkPrimary)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
        }
    }

    private var systemSection: some View {
        HardwarePanelCard(title: "macOS System Action") {
            VStack(spacing: 6) {
                ForEach(SystemAction.allCases, id: \.self) { sys in
                    let selected = systemAction == sys
                    HardwareKeycapButton(isActive: selected, cornerRadius: 9) {
                        systemAction = sys
                    } label: {
                        HStack {
                            HardwareLED(color: palette.energyMid, isLit: selected, size: 5)
                            Text(sys.displayName)
                                .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                                .foregroundStyle(palette.inkPrimary)
                            Spacer()
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                    }
                }
            }
        }
    }

    private var toolSection: some View {
        HardwarePanelCard(title: "Drawing Tool") {
            HStack(spacing: 8) {
                ForEach([("eraser", "Eraser (E)", "eraser"), ("brush", "Brush (B)", "paintbrush.pointed")], id: \.0) { value, label, symbol in
                    let selected = toolName == value
                    HardwareKeycapButton(isActive: selected, cornerRadius: 10) {
                        toolName = value
                    } label: {
                        HStack(spacing: 6) {
                            HardwareLED(color: palette.energyMid, isLit: selected, size: 5)
                            Image(systemName: symbol)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(selected ? palette.energyBadgeInk : palette.inkSecondary)
                            Text(label)
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .foregroundStyle(palette.inkPrimary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                    }
                }
            }
        }
    }

    private var macroSection: some View {
        VStack(spacing: 14) {
            HardwarePanelCard(title: "Macro Timeline", badge: "\(macroSteps.count) steps") {
                if macroSteps.isEmpty {
                    Text("No steps yet. Add key actions or delays below.")
                        .font(.system(size: 12.5, design: .rounded))
                        .foregroundStyle(palette.inkSecondary)
                } else {
                    ForEach(Array(macroSteps.enumerated()), id: \.offset) { index, step in
                        HStack(spacing: 8) {
                            Text("\(index + 1).")
                                .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(palette.energyBadgeInk)
                            Text(ActionDisplayFormatter.describe(step))
                                .font(.system(size: 13, weight: .medium, design: .rounded))
                                .foregroundStyle(palette.inkPrimary)
                            Spacer()
                            Button {
                                guard index > 0 else { return }
                                macroSteps.swapAt(index, index - 1)
                            } label: {
                                Image(systemName: "arrow.up")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(palette.inkSecondary)
                            }
                            .buttonStyle(.borderless)
                            .disabled(index == 0)

                            Button {
                                guard index + 1 < macroSteps.count else { return }
                                macroSteps.swapAt(index, index + 1)
                            } label: {
                                Image(systemName: "arrow.down")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(palette.inkSecondary)
                            }
                            .buttonStyle(.borderless)
                            .disabled(index + 1 >= macroSteps.count)

                            Button(role: .destructive) {
                                macroSteps.remove(at: index)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(palette.statusDanger)
                            }
                            .buttonStyle(.borderless)
                        }
                        .padding(.vertical, 4)
                        if index + 1 < macroSteps.count {
                            HardwareDivider()
                        }
                    }
                }
            }

            HardwarePanelCard(title: "Add Step") {
                HStack {
                    Text("Key")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(palette.inkPrimary)
                    Spacer()
                    Picker("Key", selection: $macroKeyCode) {
                        ForEach(MacVirtualKey.catalog) { entry in
                            Text(entry.label).tag(entry.keyCode)
                        }
                    }
                    .tint(palette.energyMid)
                }

                modifierToggles(binding: $macroModifiers)

                HStack(spacing: 8) {
                    HardwareKeycapButton(isActive: true, cornerRadius: 9) {
                        macroSteps.append(.keyDown(macroKeyCode, modifiers: macroModifiers))
                        macroSteps.append(.delayMs(30))
                        macroSteps.append(.keyUp(macroKeyCode))
                    } label: {
                        Text("+ Key Tap")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(palette.energyBadgeInk)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                    }

                    HardwareKeycapButton(cornerRadius: 9) {
                        macroSteps.append(.keyDown(macroKeyCode, modifiers: macroModifiers))
                    } label: {
                        Text("+ Down")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(palette.inkPrimary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                    }

                    HardwareKeycapButton(cornerRadius: 9) {
                        macroSteps.append(.keyUp(macroKeyCode))
                    } label: {
                        Text("+ Up")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(palette.inkPrimary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                    }
                }

                HardwareDivider()

                HStack {
                    Text("Delay")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(palette.inkPrimary)
                    Spacer()
                    Picker("Delay", selection: $macroDelayMs) {
                        Text("25 ms").tag(UInt32(25))
                        Text("50 ms").tag(UInt32(50))
                        Text("100 ms").tag(UInt32(100))
                        Text("250 ms").tag(UInt32(250))
                        Text("500 ms").tag(UInt32(500))
                    }
                    .tint(palette.energyMid)

                    HardwareKeycapButton(cornerRadius: 8) {
                        macroSteps.append(.delayMs(macroDelayMs))
                    } label: {
                        Text("+ Delay")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(palette.inkPrimary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                    }
                }
            }
        }
    }

    private func modifierToggles(binding: Binding<UInt16>) -> some View {
        HStack(spacing: 8) {
            modifierToggle(title: "⌘", mask: ModifierMask.command, binding: binding)
            modifierToggle(title: "⇧", mask: ModifierMask.shift, binding: binding)
            modifierToggle(title: "⌥", mask: ModifierMask.option, binding: binding)
            modifierToggle(title: "⌃", mask: ModifierMask.control, binding: binding)
        }
    }

    private func modifierToggle(
        title: String,
        mask: ModifierMask,
        binding: Binding<UInt16>
    ) -> some View {
        let isOn = (binding.wrappedValue & mask.rawValue) != 0
        return HardwareKeycapButton(isActive: isOn, ramp: .warmTactile, cornerRadius: 9) {
            if isOn {
                binding.wrappedValue &= ~mask.rawValue
            } else {
                binding.wrappedValue |= mask.rawValue
            }
        } label: {
            VStack(spacing: 3) {
                HardwareLED(color: palette.tactileMid, isLit: isOn, size: 4.5)
                Text(title)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(palette.inkPrimary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
        }
    }
}

struct GesturePatternEditorSheet: View {
    let isNew: Bool
    var embeddedInNavigation: Bool = false
    @ObservedObject var coordinator: SessionCoordinator
    let onSave: (GesturePattern) -> Void
    let onDelete: (() -> Void)?

    @ObservedObject private var gestureEngine = GestureEngine.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    private let originalID: UInt16
    @State private var gestureID: Int
    @State private var tokens: [String]
    @State private var selectedToken: GestureToken = .tap4
    @State private var isRecordingGesture = false
    @State private var showManualID = false

    private var palette: TactorPalette {
        TactorPalette.resolved(for: colorScheme, contrast: colorSchemeContrast)
    }

    init(
        pattern: GesturePattern,
        isNew: Bool,
        embeddedInNavigation: Bool = false,
        coordinator: SessionCoordinator,
        onSave: @escaping (GesturePattern) -> Void,
        onDelete: (() -> Void)?
    ) {
        self.isNew = isNew
        self.embeddedInNavigation = embeddedInNavigation
        self.coordinator = coordinator
        self.onSave = onSave
        self.onDelete = onDelete
        self.originalID = pattern.id
        _gestureID = State(initialValue: Int(pattern.id))
        _tokens = State(initialValue: pattern.tokens)
    }

    private var selectedCatalogEntry: GestureCatalogEntry? {
        coordinator.macGestureCatalog.first { Int($0.id) == gestureID }
    }

    private var prefixConflicts: [GesturePattern] {
        gestureEngine.conflictingPatterns(for: tokens, excludingID: isNew ? nil : originalID)
    }

    var body: some View {
        Group {
            if embeddedInNavigation {
                VStack(spacing: 0) {
                    WorkspaceHeaderBar(
                        title: isNew ? "New Gesture" : "Edit Gesture",
                        showBack: true,
                        onBack: { dismiss() }
                    ) {
                        saveButton
                    }
                    patternContent
                }
            } else {
                NavigationStack {
                    patternContent
                        .navigationTitle(isNew ? "New Gesture" : "Edit Gesture")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Cancel") { dismiss() }
                            }
                            ToolbarItem(placement: .confirmationAction) {
                                saveButton
                            }
                        }
                }
            }
        }
    }

    private var saveButton: some View {
        Button("Save") {
            onSave(GesturePattern(id: UInt16(clamping: gestureID), tokens: tokens))
            dismiss()
        }
        .fontWeight(.semibold)
        .foregroundStyle(tokens.isEmpty ? palette.inkMuted : palette.energyBadgeInk)
        .disabled(tokens.isEmpty)
    }

    private var patternContent: some View {
        ZStack {
            palette.canvasChassis.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HardwarePanelCard(
                        title: "Trigger Gesture → Mac Action",
                        badge: selectedCatalogEntry?.name ?? "Action #\(gestureID)"
                    ) {
                        if !coordinator.macGestureCatalog.isEmpty {
                            HStack {
                                Text("Mac Action")
                                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                                    .foregroundStyle(palette.inkPrimary)
                                Spacer()
                                Picker("Mac Action", selection: $gestureID) {
                                    ForEach(coordinator.macGestureCatalog) { entry in
                                        if let numeric = Int(entry.id) {
                                            Text("\(entry.name) · \(entry.summary)")
                                                .tag(numeric)
                                        }
                                    }
                                    if selectedCatalogEntry == nil {
                                        Text("Custom Action #\(gestureID)")
                                            .tag(gestureID)
                                    }
                                }
                                .tint(palette.energyMid)
                            }

                            if !coordinator.isConnected, let syncedAt = coordinator.lastGestureCatalogSync {
                                Text("Offline · Last synced \(syncedAt.formatted(date: .abbreviated, time: .shortened))")
                                    .font(.caption)
                                    .foregroundStyle(palette.inkMuted)
                            }
                        } else {
                            HStack(spacing: 8) {
                                Image(systemName: "macwindow.badge.plus")
                                    .foregroundStyle(palette.inkSecondary)
                                Text("Connect to your Mac (or assign actions in MacHost → Gesture Map…) to see named Mac actions here.")
                                    .font(.caption)
                                    .foregroundStyle(palette.inkSecondary)
                            }
                        }

                        HardwareDivider()

                        DisclosureGroup("Advanced: Manual Action ID", isExpanded: $showManualID) {
                            HStack {
                                Text("Mac Action ID")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(palette.inkSecondary)
                                Spacer()
                                Stepper("#\(gestureID)", value: $gestureID, in: 1...999)
                                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(palette.inkPrimary)
                                    .fixedSize()
                            }
                            .padding(.top, 6)
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.inkSecondary)
                        .tint(palette.energyBadgeInk)
                    }

                    HardwarePanelCard(
                        title: "Touch Sequence",
                        badge: "Step \(tokens.count) of 3"
                    ) {
                        if tokens.isEmpty {
                            Text("Record a multi-finger gesture below or add up to 3 steps.")
                                .font(.system(size: 12.5, design: .rounded))
                                .foregroundStyle(palette.inkSecondary)
                        } else {
                            ForEach(Array(tokens.enumerated()), id: \.offset) { index, raw in
                                let label = (GestureToken(rawValue: raw)?.title ?? raw).capitalized
                                HStack {
                                    Text("\(index + 1). \(label)")
                                        .font(.system(size: 13.5, weight: .medium, design: .rounded))
                                        .foregroundStyle(palette.inkPrimary)
                                    Spacer()
                                    Button(role: .destructive) {
                                        tokens.remove(at: index)
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundStyle(palette.statusDanger)
                                    }
                                    .buttonStyle(.borderless)
                                    .accessibilityLabel("Remove step \(index + 1)")
                                }
                                if index + 1 < tokens.count {
                                    HardwareDivider()
                                }
                            }
                        }

                        if !prefixConflicts.isEmpty {
                            HardwareDivider()
                            let conflictLabels = prefixConflicts.map { other in
                                let name = coordinator.macGestureCatalog.first { Int($0.id) == Int(other.id) }?.name ?? "#\(other.id)"
                                return "\(name) (\(GestureEngine.readableSequence(for: other.tokens)))"
                            }.joined(separator: ", ")
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(palette.statusWarning)
                                    .padding(.top, 2)
                                Text("Prefix conflict with \(conflictLabels). Shorter sequences trigger immediately and may shadow longer ones.")
                                    .font(.caption)
                                    .foregroundStyle(palette.inkPrimary)
                            }
                            .padding(8)
                            .tactorSurface(.recessed, cornerRadius: 8)
                        }

                        if tokens.count < 3 {
                            HardwareDivider()

                            HardwareKeycapButton(isActive: isRecordingGesture, ramp: .warmTactile, cornerRadius: 9) {
                                isRecordingGesture.toggle()
                            } label: {
                                HStack {
                                    Image(systemName: isRecordingGesture ? "hand.tap.fill" : "hand.draw")
                                    Text(isRecordingGesture ? "Stop Recording Gesture" : "Record Gesture on Pad")
                                    Spacer()
                                    Text("3–5 fingers")
                                        .font(.caption)
                                        .foregroundStyle(palette.inkMuted)
                                }
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(isRecordingGesture ? palette.tactileBadgeInk : palette.inkPrimary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 9)
                            }

                            if isRecordingGesture {
                                GestureTokenRecorderPad { token in
                                    guard tokens.count < 3 else { return }
                                    tokens.append(token.rawValue)
                                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                                    if tokens.count >= 3 {
                                        isRecordingGesture = false
                                    }
                                }
                                .frame(height: 112)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .strokeBorder(palette.tactileMid.opacity(0.6), lineWidth: 1)
                                )
                            }

                            HStack {
                                Picker("Step", selection: $selectedToken) {
                                    ForEach(GestureToken.allCases) { token in
                                        Text(token.title.capitalized).tag(token)
                                    }
                                }
                                .tint(palette.energyMid)

                                HardwareKeycapButton(isActive: true, cornerRadius: 9) {
                                    tokens.append(selectedToken.rawValue)
                                } label: {
                                    Text("Add Step")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(palette.energyBadgeInk)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 8)
                                }
                            }
                        }
                    }

                    if !isNew, let onDelete {
                        HardwareKeycapButton(accent: palette.statusDanger, cornerRadius: 10) {
                            onDelete()
                            dismiss()
                        } label: {
                            HStack {
                                Spacer()
                                Text("Remove Gesture Binding (keeps Mac action)")
                                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                                    .foregroundStyle(palette.statusDanger)
                                Spacer()
                            }
                            .padding(.vertical, 12)
                        }
                    }
                }
                .padding(16)
            }
        }
    }
}

// MARK: - Hardware Shortcut Recorder

private struct HardwareShortcutCaptureRepresentable: UIViewRepresentable {
    let onCapture: (UInt16, UInt16) -> Void

    func makeUIView(context: Context) -> ShortcutCaptureUIView {
        let view = ShortcutCaptureUIView()
        view.onCapture = onCapture
        DispatchQueue.main.async {
            view.becomeFirstResponder()
        }
        return view
    }

    func updateUIView(_ uiView: ShortcutCaptureUIView, context: Context) {
        uiView.onCapture = onCapture
        if uiView.window != nil && !uiView.isFirstResponder {
            DispatchQueue.main.async {
                uiView.becomeFirstResponder()
            }
        }
    }

    final class ShortcutCaptureUIView: UIView {
        var onCapture: ((UInt16, UInt16) -> Void)?

        override var canBecomeFirstResponder: Bool { true }

        override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
            for press in presses {
                guard let key = press.key else { continue }
                let hid = UInt16(key.keyCode.rawValue)
                if let code = KeyboardCaptureView.macKeyCode(for: hid) {
                    let mods = KeyboardCaptureView.modifiers(from: key.modifierFlags)
                    onCapture?(code, mods)
                    return
                }
            }
            super.pressesBegan(presses, with: event)
        }
    }
}

// MARK: - Interactive Multi-Finger Gesture Token Recorder

private struct GestureTokenRecorderPad: UIViewRepresentable {
    let onTokenRecognized: (GestureToken) -> Void

    func makeUIView(context: Context) -> RecorderUIView {
        let view = RecorderUIView()
        view.onTokenRecognized = onTokenRecognized
        return view
    }

    func updateUIView(_ uiView: RecorderUIView, context: Context) {
        uiView.onTokenRecognized = onTokenRecognized
    }

    final class RecorderUIView: UIView {
        var onTokenRecognized: ((GestureToken) -> Void)?

        private let hintLabel = UILabel()
        private var startCentroid: CGPoint = .zero
        private var startSpread: CGFloat = 0
        private var maxFingers = 0
        private var resolved = false

        override init(frame: CGRect) {
            super.init(frame: frame)
            isMultipleTouchEnabled = true
            backgroundColor = UIColor.secondarySystemBackground

            hintLabel.translatesAutoresizingMaskIntoConstraints = false
            hintLabel.text = "Perform a 3–5 finger tap, 4-finger swipe, or 5-finger pinch/spread here"
            hintLabel.font = .preferredFont(forTextStyle: .caption1)
            hintLabel.textColor = .secondaryLabel
            hintLabel.numberOfLines = 2
            hintLabel.textAlignment = .center
            addSubview(hintLabel)
            NSLayoutConstraint.activate([
                hintLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
                hintLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
                hintLabel.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 12),
                hintLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -12)
            ])
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            let active = activeFingerTouches(event)
            if active.count >= maxFingers {
                maxFingers = active.count
                startCentroid = centroid(of: active)
                startSpread = spread(of: active)
                resolved = false
            }
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard !resolved else { return }
            let active = activeFingerTouches(event)
            guard active.count >= 4 else { return }
            let current = centroid(of: active)
            let dx = current.x - startCentroid.x
            let dy = current.y - startCentroid.y

            if active.count >= 5 {
                let delta = spread(of: active) - startSpread
                if abs(delta) >= 50 {
                    resolved = true
                    emit(delta > 0 ? .spread5 : .pinch5)
                    return
                }
            }

            if active.count == 4, max(abs(dx), abs(dy)) >= 45 {
                resolved = true
                if abs(dx) >= abs(dy) {
                    emit(dx < 0 ? .swipe4Left : .swipe4Right)
                } else {
                    emit(dy < 0 ? .swipe4Up : .swipe4Down)
                }
            }
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            let remaining = (event?.allTouches ?? []).filter {
                $0.type != .pencil && $0.phase != .ended && $0.phase != .cancelled
            }
            guard remaining.isEmpty else { return }
            if !resolved {
                switch maxFingers {
                case 3: emit(.tap3)
                case 4: emit(.tap4)
                case 5...: emit(.tap5)
                default: break
                }
            }
            maxFingers = 0
            resolved = false
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            maxFingers = 0
            resolved = false
        }

        private func emit(_ token: GestureToken) {
            hintLabel.text = "Recorded: \(token.title.capitalized)"
            onTokenRecognized?(token)
        }

        private func activeFingerTouches(_ event: UIEvent?) -> [UITouch] {
            (event?.allTouches ?? []).filter {
                $0.type != .pencil && ($0.phase == .began || $0.phase == .moved || $0.phase == .stationary)
            }
        }

        private func centroid(of touches: [UITouch]) -> CGPoint {
            let sum = touches.reduce(CGPoint.zero) { acc, t in
                let p = t.location(in: self)
                return CGPoint(x: acc.x + p.x, y: acc.y + p.y)
            }
            let c = CGFloat(max(touches.count, 1))
            return CGPoint(x: sum.x / c, y: sum.y / c)
        }

        private func spread(of touches: [UITouch]) -> CGFloat {
            let center = centroid(of: touches)
            let total = touches.reduce(CGFloat(0)) { acc, t in
                let p = t.location(in: self)
                return acc + hypot(p.x - center.x, p.y - center.y)
            }
            return total / CGFloat(max(touches.count, 1))
        }
    }
}
