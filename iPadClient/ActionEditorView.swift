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
    let onTest: ((Action) -> Void)?
    let onSave: (Action) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var kind: ActionKindSelection
    @State private var keyCode: UInt16
    @State private var modifiers: UInt16
    @State private var systemAction: SystemAction
    @State private var toolName: String
    @State private var macroSteps: [MacroStep]

    @State private var macroKeyCode: UInt16 = 6 // Z
    @State private var macroModifiers: UInt16 = ModifierMask.command.rawValue
    @State private var macroDelayMs: UInt32 = 50

    init(
        title: String,
        initialAction: Action,
        embeddedInNavigation: Bool = false,
        onTest: ((Action) -> Void)? = nil,
        onSave: @escaping (Action) -> Void
    ) {
        self.title = title
        self.embeddedInNavigation = embeddedInNavigation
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

    var body: some View {
        Group {
            if embeddedInNavigation {
                editorContent
                    .navigationTitle(title)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            saveButton
                        }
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
        .preferredColorScheme(.dark)
    }

    private var saveButton: some View {
        Button("Save") {
            onSave(builtAction)
            dismiss()
        }
        .fontWeight(.semibold)
        .foregroundStyle(canSave ? HardwarePalette.cyan : .secondary)
        .disabled(!canSave)
    }

    private var editorContent: some View {
        ZStack {
            HardwarePalette.chassis.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HardwarePanelCard(title: "Action Type") {
                        LiquidGlassGroup(spacing: 4) {
                            HStack(spacing: 4) {
                                ForEach(ActionKindSelection.allCases) { item in
                                    let selected = kind == item
                                    Button {
                                        kind = item
                                    } label: {
                                        Text(item.title)
                                            .font(.system(size: 12.5, weight: .semibold))
                                            .foregroundStyle(selected ? Color.black : .white.opacity(0.84))
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 7)
                                            .background(
                                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                                    .fill(selected ? Color.white : Color.clear)
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(3)
                            .liquidGlass(in: RoundedRectangle(cornerRadius: 12, style: .continuous), interactive: true)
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

                    HardwarePanelCard(title: "Preview", badge: ActionDisplayFormatter.describe(builtAction)) {
                        if let onTest {
                            HardwareKeycapButton(isActive: canSave, accent: HardwarePalette.green, cornerRadius: 10) {
                                onTest(builtAction)
                            } label: {
                                HStack {
                                    HardwareLED(color: HardwarePalette.green, isLit: canSave)
                                    Text("Test Action on Mac")
                                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                                    Spacer()
                                    Image(systemName: "play.fill")
                                        .font(.system(size: 11))
                                        .foregroundStyle(HardwarePalette.green)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                            }
                            .disabled(!canSave)
                        }
                    }
                }
                .padding(16)
            }
        }
    }

    private var keySection: some View {
        HardwarePanelCard(title: "Key Shortcut", badge: "Code \(keyCode)") {
            HStack {
                Text("Preset Key")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                Spacer()
                Picker("Preset Key", selection: $keyCode) {
                    ForEach(MacVirtualKey.catalog) { entry in
                        Text("\(entry.label) (\(entry.keyCode))").tag(entry.keyCode)
                    }
                    if !MacVirtualKey.catalog.contains(where: { $0.keyCode == keyCode }) {
                        Text("Custom (\(keyCode))").tag(keyCode)
                    }
                }
                .tint(HardwarePalette.cyan)
            }

            HardwareDivider()

            HStack {
                Text("Raw Keycode")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                Spacer()
                Stepper("\(keyCode)", value: $keyCode, in: 0...127)
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    .fixedSize()
            }

            HardwareDivider()
            Text("Modifiers")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.6))
            modifierToggles(binding: $modifiers)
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
                            HardwareLED(color: HardwarePalette.cyan, isLit: selected, size: 5)
                            Text(sys.displayName)
                                .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white.opacity(0.9))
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
                            HardwareLED(color: HardwarePalette.cyan, isLit: selected, size: 5)
                            Image(systemName: symbol)
                                .font(.system(size: 13, weight: .semibold))
                            Text(label)
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                        }
                        .foregroundStyle(.white)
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
                        .foregroundStyle(.white.opacity(0.55))
                } else {
                    ForEach(Array(macroSteps.enumerated()), id: \.offset) { index, step in
                        HStack(spacing: 8) {
                            Text("\(index + 1).")
                                .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(HardwarePalette.cyan)
                            Text(ActionDisplayFormatter.describe(step))
                                .font(.system(size: 13, weight: .medium, design: .rounded))
                            Spacer()
                            Button {
                                guard index > 0 else { return }
                                macroSteps.swapAt(index, index - 1)
                            } label: {
                                Image(systemName: "arrow.up")
                                    .font(.system(size: 12, weight: .bold))
                            }
                            .buttonStyle(.borderless)
                            .disabled(index == 0)

                            Button {
                                guard index + 1 < macroSteps.count else { return }
                                macroSteps.swapAt(index, index + 1)
                            } label: {
                                Image(systemName: "arrow.down")
                                    .font(.system(size: 12, weight: .bold))
                            }
                            .buttonStyle(.borderless)
                            .disabled(index + 1 >= macroSteps.count)

                            Button(role: .destructive) {
                                macroSteps.remove(at: index)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(HardwarePalette.danger)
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
                    Spacer()
                    Picker("Key", selection: $macroKeyCode) {
                        ForEach(MacVirtualKey.catalog) { entry in
                            Text(entry.label).tag(entry.keyCode)
                        }
                    }
                    .tint(HardwarePalette.cyan)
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
                            .foregroundStyle(HardwarePalette.cyan)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                    }

                    HardwareKeycapButton(cornerRadius: 9) {
                        macroSteps.append(.keyDown(macroKeyCode, modifiers: macroModifiers))
                    } label: {
                        Text("+ Down")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.85))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                    }

                    HardwareKeycapButton(cornerRadius: 9) {
                        macroSteps.append(.keyUp(macroKeyCode))
                    } label: {
                        Text("+ Up")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.85))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                    }
                }

                HardwareDivider()

                HStack {
                    Text("Delay")
                        .font(.system(size: 14, weight: .semibold))
                    Spacer()
                    Picker("Delay", selection: $macroDelayMs) {
                        Text("25 ms").tag(UInt32(25))
                        Text("50 ms").tag(UInt32(50))
                        Text("100 ms").tag(UInt32(100))
                        Text("250 ms").tag(UInt32(250))
                        Text("500 ms").tag(UInt32(500))
                    }
                    .tint(HardwarePalette.cyan)

                    HardwareKeycapButton(cornerRadius: 8) {
                        macroSteps.append(.delayMs(macroDelayMs))
                    } label: {
                        Text("+ Delay")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.9))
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
        return HardwareKeycapButton(isActive: isOn, cornerRadius: 9) {
            if isOn {
                binding.wrappedValue &= ~mask.rawValue
            } else {
                binding.wrappedValue |= mask.rawValue
            }
        } label: {
            VStack(spacing: 3) {
                HardwareLED(color: HardwarePalette.cyan, isLit: isOn, size: 4.5)
                Text(title)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
        }
    }
}

struct GesturePatternEditorSheet: View {
    let isNew: Bool
    var embeddedInNavigation: Bool = false
    let onSave: (GesturePattern) -> Void
    let onDelete: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var gestureID: Int
    @State private var tokens: [String]
    @State private var selectedToken: GestureToken = .tap4

    init(
        pattern: GesturePattern,
        isNew: Bool,
        embeddedInNavigation: Bool = false,
        onSave: @escaping (GesturePattern) -> Void,
        onDelete: (() -> Void)?
    ) {
        self.isNew = isNew
        self.embeddedInNavigation = embeddedInNavigation
        self.onSave = onSave
        self.onDelete = onDelete
        _gestureID = State(initialValue: Int(pattern.id))
        _tokens = State(initialValue: pattern.tokens)
    }

    var body: some View {
        Group {
            if embeddedInNavigation {
                patternContent
                    .navigationTitle(isNew ? "New Gesture" : "Edit Gesture")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            saveButton
                        }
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
        .preferredColorScheme(.dark)
    }

    private var saveButton: some View {
        Button("Save") {
            onSave(GesturePattern(id: UInt16(clamping: gestureID), tokens: tokens))
            dismiss()
        }
        .fontWeight(.semibold)
        .foregroundStyle(tokens.isEmpty ? Color.secondary : HardwarePalette.cyan)
        .disabled(tokens.isEmpty)
    }

    private var patternContent: some View {
        ZStack {
            HardwarePalette.chassis.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HardwarePanelCard(title: "Mac Gesture Map Target", badge: "ID \(gestureID)") {
                        HStack {
                            Text("Gesture ID")
                                .font(.system(size: 14, weight: .semibold, design: .rounded))
                            Spacer()
                            Stepper("\(gestureID)", value: $gestureID, in: 1...999)
                                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                                .fixedSize()
                        }
                        Text("Matches IDs in MacHost → Gesture Map… (Defaults: 1 = Cmd+Tab, 2 = Dark Mode, 3 = Terminal).")
                            .font(.system(size: 11.5, design: .rounded))
                            .foregroundStyle(.white.opacity(0.55))
                    }

                    HardwarePanelCard(title: "Touch Sequence (1–3 steps)", badge: "\(tokens.count)/3") {
                        if tokens.isEmpty {
                            Text("Add 1 to 3 touch tokens below.")
                                .font(.system(size: 12.5, design: .rounded))
                                .foregroundStyle(.white.opacity(0.55))
                        } else {
                            ForEach(Array(tokens.enumerated()), id: \.offset) { index, raw in
                                let label = GestureToken(rawValue: raw)?.title ?? raw
                                HStack {
                                    Text("\(index + 1). \(label)")
                                        .font(.system(size: 13.5, weight: .medium, design: .rounded))
                                    Spacer()
                                    Text(raw)
                                        .font(.system(size: 11.5, design: .monospaced))
                                        .foregroundStyle(HardwarePalette.cyan)
                                    Button(role: .destructive) {
                                        tokens.remove(at: index)
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundStyle(HardwarePalette.danger)
                                    }
                                    .buttonStyle(.borderless)
                                }
                                if index + 1 < tokens.count {
                                    HardwareDivider()
                                }
                            }
                        }

                        if tokens.count < 3 {
                            HardwareDivider()
                            HStack {
                                Picker("Token", selection: $selectedToken) {
                                    ForEach(GestureToken.allCases) { token in
                                        Text("\(token.title) (\(token.rawValue))").tag(token)
                                    }
                                }
                                .tint(HardwarePalette.cyan)

                                HardwareKeycapButton(isActive: true, cornerRadius: 9) {
                                    tokens.append(selectedToken.rawValue)
                                } label: {
                                    Text("Add")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(HardwarePalette.cyan)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 8)
                                }
                            }
                        }
                    }

                    if !isNew, let onDelete {
                        HardwareKeycapButton(accent: HardwarePalette.danger, cornerRadius: 10) {
                            onDelete()
                            dismiss()
                        } label: {
                            HStack {
                                Spacer()
                                Text("Delete Gesture Pattern")
                                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                                    .foregroundStyle(HardwarePalette.danger)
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
