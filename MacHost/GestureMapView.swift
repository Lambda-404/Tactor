import AppKit
import SwiftUI
import VPadProtocol

struct GestureMapView: View {
    static let windowID = "gesture-map"

    @ObservedObject private var hostStatus = HostStatus.shared
    @State private var actions: [UInt16: GestureAction]
    @State private var actionNames: [UInt16: String]
    @State private var selectedID: UInt16?
    @State private var statusMessage: String?
    @State private var statusKind: MacStatusPill.Kind = .neutral

    @State private var draftName: String
    @State private var kind: ActionKind
    @State private var keyCodesText: String
    @State private var activeModifiers: Set<ModifierKey>
    @State private var scriptPath: String
    @State private var scriptArguments: String
    @State private var showRawKeyCodes = false
    @State private var isRecordingShortcut = false
    @State private var keyMonitor: Any?
    @State private var showResetConfirm = false
    @State private var pendingSwitchTarget: PendingSwitch?

    private enum PendingSwitch {
        case select(UInt16)
        case addNew
    }

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    init() {
        let loaded = GestureMapper.shared.allActions()
        let loadedNames = GestureMapper.shared.allNames()
        let firstID = loaded.keys.sorted().first
        _actions = State(initialValue: loaded)
        _actionNames = State(initialValue: loadedNames)
        _selectedID = State(initialValue: firstID)

        if let id = firstID, let action = loaded[id] {
            _draftName = State(initialValue: loadedNames[id] ?? GestureMapper.shared.name(for: id))
            switch action {
            case .keyMacro(let strokes):
                _kind = State(initialValue: .keyMacro)
                _keyCodesText = State(initialValue: strokes.map { String($0.keyCode) }.joined(separator: ", "))
                let mask = strokes.first?.modifiers ?? 0
                _activeModifiers = State(initialValue: Set(ModifierKey.allCases.filter { mask & $0.flag != 0 }))
                _scriptPath = State(initialValue: "")
                _scriptArguments = State(initialValue: "")
            case .runScript(let path, let arguments):
                _kind = State(initialValue: .runScript)
                _keyCodesText = State(initialValue: "")
                _activeModifiers = State(initialValue: [])
                _scriptPath = State(initialValue: path)
                _scriptArguments = State(initialValue: arguments.joined(separator: "\n"))
            }
        } else {
            _draftName = State(initialValue: "")
            _kind = State(initialValue: .keyMacro)
            _keyCodesText = State(initialValue: "")
            _activeModifiers = State(initialValue: [])
            _scriptPath = State(initialValue: "")
            _scriptArguments = State(initialValue: "")
        }
    }

    private var palette: MacPalette {
        MacPalette.resolved(for: colorScheme, contrast: colorSchemeContrast)
    }

    private var parsedKeyCodes: [UInt16] {
        keyCodesText
            .split(separator: ",")
            .compactMap { UInt16($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
    }

    private var currentDraftAction: GestureAction? {
        if kind == .keyMacro {
            let codes = parsedKeyCodes
            guard !codes.isEmpty else { return nil }
            let mask = activeModifiers.reduce(UInt16(0)) { $0 | $1.flag }
            return .keyMacro(codes.map { KeyStroke(keyCode: $0, modifiers: mask) })
        } else {
            let path = scriptPath.trimmingCharacters(in: .whitespacesAndNewlines)
            guard path.hasPrefix("/") else { return nil }
            let arguments = scriptArguments
                .split(separator: "\n")
                .map(String.init)
                .filter { !$0.isEmpty }
            return .runScript(path: path, arguments: arguments)
        }
    }

    private var hasUnsavedChanges: Bool {
        if actions != GestureMapper.shared.allActions() { return true }
        if actionNames != GestureMapper.shared.allNames() { return true }
        guard let id = selectedID else { return false }
        if let savedAction = actions[id], let built = currentDraftAction, built != savedAction {
            return true
        }
        let savedName = actionNames[id] ?? GestureMapper.shared.name(for: id)
        if draftName.trimmingCharacters(in: .whitespacesAndNewlines) != savedName {
            return true
        }
        return false
    }

    var body: some View {
        ZStack {
            palette.canvasChassis.ignoresSafeArea()

            HStack(alignment: .top, spacing: 14) {
                sidebar
                    .frame(width: 256)
                editor
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(16)
        }
        .frame(minWidth: 740, minHeight: 520)
        .onAppear {
            reload()
            if selectedID == nil {
                selectedID = sortedIDs.first
            }
            loadDraft()
        }
        .onDisappear {
            stopRecordingShortcut()
        }
        .confirmationDialog(
            "Reset all gesture actions to defaults?",
            isPresented: $showResetConfirm,
            titleVisibility: .visible
        ) {
            Button("Reset to Defaults", role: .destructive) { resetDefaults() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Custom key macros and script bindings will be replaced.")
        }
        .confirmationDialog(
            "Save changes before switching?",
            isPresented: Binding(
                get: { pendingSwitchTarget != nil },
                set: { if !$0 { pendingSwitchTarget = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Save Changes") {
                if saveAll(), let target = pendingSwitchTarget {
                    pendingSwitchTarget = nil
                    applySwitch(target)
                }
            }
            Button("Discard Changes", role: .destructive) {
                discardChanges()
                if let target = pendingSwitchTarget {
                    pendingSwitchTarget = nil
                    applySwitch(target)
                }
            }
            Button("Cancel", role: .cancel) {
                pendingSwitchTarget = nil
            }
        }
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        MacStudioCard(title: "Gesture Map") {
            Button {
                requestAddGesture()
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 12, weight: .bold))
            }
            .buttonStyle(MacChipButtonStyle(isSelected: true))
            .help("Add New Gesture Action")
        } content: {
            ScrollView {
                VStack(spacing: 6) {
                    ForEach(sortedIDs, id: \.self) { id in
                        let isSelected = selectedID == id
                        let title = actionNames[id] ?? GestureMapper.shared.name(for: id)
                        Button {
                            requestSelect(id)
                        } label: {
                            HStack(spacing: 10) {
                                RoundedRectangle(cornerRadius: 2, style: .continuous)
                                    .fill(isSelected ? palette.energyTip : Color.clear)
                                    .frame(width: 3, height: 30)

                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(title)
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundStyle(isSelected ? palette.energyBadgeInk : palette.inkPrimary)
                                            .lineLimit(1)
                                        Spacer(minLength: 4)
                                        Text("#\(id)")
                                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                            .foregroundStyle(palette.inkMuted)
                                    }
                                    Text(summary(for: id))
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(palette.inkSecondary)
                                        .lineLimit(1)
                                }
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 7)
                            .background(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(isSelected ? palette.surfaceRaised : Color.clear)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .strokeBorder(
                                        isSelected ? palette.energyMid.opacity(0.65) : palette.boundary.opacity(0.45),
                                        lineWidth: isSelected ? 1 : 0.5
                                    )
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button("Duplicate") { duplicateGesture(id) }
                            Divider()
                            Button("Delete", role: .destructive) { deleteGesture(id) }
                        }
                    }
                }
            }
            .frame(minHeight: 330)

            Rectangle()
                .fill(palette.boundary)
                .frame(height: 1)

            HStack {
                Text("\(sortedIDs.count) action\(sortedIDs.count == 1 ? "" : "s")")
                    .font(.system(size: 11.5))
                    .foregroundStyle(palette.inkMuted)
                Spacer()
                Button("Reset Defaults") {
                    showResetConfirm = true
                }
                .buttonStyle(MacChipButtonStyle())
            }
        }
    }

    // MARK: - Editor

    @ViewBuilder
    private var editor: some View {
        if let id = selectedID {
            let syncTitle = hasUnsavedChanges
                ? "Unsaved edits"
                : (hostStatus.isConnected ? "Synced to iPad" : "Saved locally")
            let syncKind: MacStatusPill.Kind = hasUnsavedChanges
                ? .warning
                : (hostStatus.isConnected ? .active : .neutral)

            MacStudioCard(title: "Action #\(id)", badge: kind.title) {
                MacStatusPill(title: syncTitle, kind: syncKind)
            } content: {
                if let statusMessage {
                    MacStatusPill(title: statusMessage, kind: statusKind)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Action Name")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.inkSecondary)
                    TextField("e.g. Switch App, Undo, New Layer", text: $draftName)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(palette.inkPrimary)
                        .padding(9)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(palette.surfaceRecessed)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .strokeBorder(palette.boundary, lineWidth: 1)
                                )
                        )
                }

                HStack(spacing: 6) {
                    ForEach(ActionKind.allCases) { actionKind in
                        Button(actionKind.title) {
                            kind = actionKind
                            if actionKind != .keyMacro {
                                stopRecordingShortcut()
                            }
                        }
                        .buttonStyle(MacChipButtonStyle(isSelected: kind == actionKind))
                    }
                    Spacer()
                }

                if kind == .keyMacro {
                    keyMacroEditor
                } else {
                    scriptEditor
                }

                Spacer(minLength: 8)

                Rectangle()
                    .fill(palette.boundary)
                    .frame(height: 1)

                HStack(spacing: 8) {
                    Button {
                        _ = saveAll()
                    } label: {
                        Label("Save", systemImage: "checkmark.circle")
                    }
                    .buttonStyle(MacPrimaryButtonStyle(cornerRadius: 9))

                    Button("Discard") {
                        discardChanges()
                    }
                    .buttonStyle(MacChipButtonStyle())
                    .disabled(!hasUnsavedChanges)

                    Spacer()

                    Button("Delete") {
                        deleteGesture(id)
                    }
                    .buttonStyle(MacChipButtonStyle(isDestructive: true))
                }
            }
        } else {
            MacStudioCard(title: "No Gesture Selected") {
                VStack(spacing: 10) {
                    Spacer()
                    Text("Select a gesture on the left to inspect or edit its binding, or click + to add a new action.")
                        .font(.system(size: 13))
                        .foregroundStyle(palette.inkSecondary)
                        .multilineTextAlignment(.center)
                    Button("+ Add Gesture Action") {
                        requestAddGesture()
                    }
                    .buttonStyle(MacPrimaryButtonStyle(cornerRadius: 9))
                    Spacer()
                }
                .frame(maxWidth: .infinity, minHeight: 320)
            }
        }
    }

    private var keyMacroEditor: some View {
        let mask = activeModifiers.reduce(UInt16(0)) { $0 | $1.flag }
        let previewChips = parsedKeyCodes.map {
            GestureMapper.describeStroke(KeyStroke(keyCode: $0, modifiers: mask))
        }

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    if isRecordingShortcut {
                        stopRecordingShortcut()
                    } else {
                        startRecordingShortcut()
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: isRecordingShortcut ? "keyboard.badge.ellipsis" : "record.circle")
                        Text(isRecordingShortcut ? "Press Shortcut Keys… (Click to Stop)" : "Record Shortcut")
                    }
                }
                .buttonStyle(MacChipButtonStyle(isSelected: isRecordingShortcut, ramp: .warmTactile))

                if !previewChips.isEmpty {
                    Text(previewChips.joined(separator: " → "))
                        .font(.system(size: 13, weight: .semibold, design: .monospaced))
                        .foregroundStyle(palette.energyBadgeInk)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(palette.surfaceRecessed)
                        )
                }

                Spacer()
            }

            Text("Modifiers (applied to each stroke)")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.inkSecondary)

            HStack(spacing: 8) {
                ForEach(ModifierKey.allCases) { modifier in
                    let isOn = activeModifiers.contains(modifier)
                    Button(modifier.title) {
                        if isOn {
                            activeModifiers.remove(modifier)
                        } else {
                            activeModifiers.insert(modifier)
                        }
                    }
                    .buttonStyle(MacChipButtonStyle(isSelected: isOn, ramp: .warmTactile))
                }
                Spacer()
            }

            DisclosureGroup("Advanced: Raw Key Codes", isExpanded: $showRawKeyCodes) {
                VStack(alignment: .leading, spacing: 6) {
                    TextField("Comma-separated macOS key codes, e.g. 48, 49", text: $keyCodesText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5, design: .monospaced))
                        .foregroundStyle(palette.inkPrimary)
                        .padding(9)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(palette.surfaceRecessed)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .strokeBorder(palette.boundary, lineWidth: 1)
                                )
                        )
                    Text("Each stroke holds for 40 ms.")
                        .font(.system(size: 11))
                        .foregroundStyle(palette.inkMuted)
                }
                .padding(.top, 6)
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(palette.inkSecondary)
        }
    }

    private var scriptEditor: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Executable Path (absolute)")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.inkSecondary)

            TextField("/usr/bin/osascript", text: $scriptPath)
                .textFieldStyle(.plain)
                .font(.system(size: 13, design: .monospaced))
                .foregroundStyle(palette.inkPrimary)
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(palette.surfaceRecessed)
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(palette.boundary, lineWidth: 1)
                        )
                )

            Text("Arguments (one per line)")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.inkSecondary)

            TextEditor(text: $scriptArguments)
                .font(.system(size: 12.5, design: .monospaced))
                .scrollContentBackground(.hidden)
                .foregroundStyle(palette.inkPrimary)
                .padding(8)
                .frame(minHeight: 120)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(palette.surfaceRecessed)
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(palette.boundary, lineWidth: 1)
                        )
                )

            Text(".scpt / .applescript runs via osascript; .sh via /bin/sh; others directly. Arguments are never shell-interpolated.")
                .font(.system(size: 11.5))
                .foregroundStyle(palette.inkMuted)
        }
    }

    // MARK: - Actions & Recording

    private func startRecordingShortcut() {
        stopRecordingShortcut()
        isRecordingShortcut = true
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let code = UInt16(event.keyCode)
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            var nextMods: Set<ModifierKey> = []
            if flags.contains(.command) { nextMods.insert(.command) }
            if flags.contains(.shift) { nextMods.insert(.shift) }
            if flags.contains(.option) { nextMods.insert(.option) }
            if flags.contains(.control) { nextMods.insert(.control) }
            Task { @MainActor in
                activeModifiers = nextMods
                keyCodesText = String(code)
                stopRecordingShortcut()
            }
            return nil
        }
    }

    private func stopRecordingShortcut() {
        isRecordingShortcut = false
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
    }

    private func requestSelect(_ id: UInt16) {
        guard id != selectedID else { return }
        if hasUnsavedChanges {
            pendingSwitchTarget = .select(id)
        } else {
            applySwitch(.select(id))
        }
    }

    private func requestAddGesture() {
        if hasUnsavedChanges {
            pendingSwitchTarget = .addNew
        } else {
            applySwitch(.addNew)
        }
    }

    private func applySwitch(_ target: PendingSwitch) {
        stopRecordingShortcut()
        statusMessage = nil
        switch target {
        case .select(let id):
            selectedID = id
            loadDraft()
        case .addNew:
            addNextGesture()
        }
    }

    private func commitSelectedDraftToMemory() -> Bool {
        guard let id = selectedID else { return true }
        if kind == .keyMacro {
            let codes = parsedKeyCodes
            guard !codes.isEmpty else {
                statusMessage = "Record a shortcut or enter at least one valid key code"
                statusKind = .danger
                return false
            }
            let mask = activeModifiers.reduce(UInt16(0)) { $0 | $1.flag }
            actions[id] = .keyMacro(codes.map { KeyStroke(keyCode: $0, modifiers: mask) })
        } else {
            let path = scriptPath.trimmingCharacters(in: .whitespacesAndNewlines)
            guard path.hasPrefix("/") else {
                statusMessage = "Script path must be absolute"
                statusKind = .danger
                return false
            }
            let arguments = scriptArguments
                .split(separator: "\n")
                .map(String.init)
                .filter { !$0.isEmpty }
            actions[id] = .runScript(path: path, arguments: arguments)
        }
        let cleanedName = draftName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanedName.isEmpty {
            actionNames[id] = cleanedName
        } else {
            actionNames.removeValue(forKey: id)
        }
        return true
    }

    @discardableResult
    private func saveAll() -> Bool {
        stopRecordingShortcut()
        guard commitSelectedDraftToMemory() else { return false }
        if GestureMapper.shared.replaceAll(actions, names: actionNames) {
            actionNames = GestureMapper.shared.allNames()
            statusMessage = hostStatus.isConnected ? "Saved and synced to iPad" : "Saved locally"
            statusKind = .active
            return true
        } else {
            statusMessage = "Failed to save gesture map"
            statusKind = .danger
            return false
        }
    }

    private func discardChanges() {
        stopRecordingShortcut()
        reload()
        loadDraft()
        statusMessage = "Changes discarded"
        statusKind = .neutral
    }

    private func resetDefaults() {
        stopRecordingShortcut()
        GestureMapper.shared.resetToDefaults()
        reload()
        selectedID = sortedIDs.first
        loadDraft()
        statusMessage = "Defaults restored"
        statusKind = .active
    }

    private func deleteGesture(_ id: UInt16) {
        stopRecordingShortcut()
        actions.removeValue(forKey: id)
        actionNames.removeValue(forKey: id)
        if selectedID == id {
            selectedID = sortedIDs.first
            loadDraft()
        }
        if GestureMapper.shared.replaceAll(actions, names: actionNames) {
            statusMessage = "Removed action #\(id)"
            statusKind = .neutral
        }
    }

    private func duplicateGesture(_ id: UInt16) {
        guard let sourceAction = actions[id],
              let nextID = nextAvailableID() else { return }
        let sourceName = actionNames[id] ?? GestureMapper.shared.name(for: id)
        actions[nextID] = sourceAction
        actionNames[nextID] = "\(sourceName) Copy"
        selectedID = nextID
        loadDraft()
    }

    private func nextAvailableID() -> UInt16? {
        (UInt16(1)...UInt16.max).first { actions[$0] == nil }
    }

    private func addNextGesture() {
        guard let nextID = nextAvailableID() else {
            statusMessage = "No free gesture IDs available"
            statusKind = .danger
            return
        }
        actions[nextID] = .keyMacro([
            KeyStroke(keyCode: VPadKeycode.tab, modifiers: ModifierMask.command.rawValue)
        ])
        actionNames[nextID] = "New Action \(nextID)"
        selectedID = nextID
        loadDraft()
        statusMessage = "New action #\(nextID) — edit and Save"
        statusKind = .warning
    }

    // MARK: - Draft

    private func loadDraft() {
        guard let id = selectedID, let action = actions[id] else {
            draftName = ""
            kind = .keyMacro
            keyCodesText = ""
            activeModifiers = []
            scriptPath = ""
            scriptArguments = ""
            return
        }

        draftName = actionNames[id] ?? GestureMapper.shared.name(for: id)
        switch action {
        case .keyMacro(let strokes):
            kind = .keyMacro
            keyCodesText = strokes.map { String($0.keyCode) }.joined(separator: ", ")
            let mask = strokes.first?.modifiers ?? 0
            activeModifiers = Set(ModifierKey.allCases.filter { mask & $0.flag != 0 })
            scriptPath = ""
            scriptArguments = ""
        case .runScript(let path, let arguments):
            kind = .runScript
            scriptPath = path
            scriptArguments = arguments.joined(separator: "\n")
            keyCodesText = ""
            activeModifiers = []
        }
    }

    private func reload() {
        actions = GestureMapper.shared.allActions()
        actionNames = GestureMapper.shared.allNames()
        if let id = selectedID, actions[id] == nil {
            selectedID = sortedIDs.first
        }
    }

    private var sortedIDs: [UInt16] {
        actions.keys.sorted()
    }

    private func summary(for id: UInt16) -> String {
        guard let action = actions[id] else { return "not configured" }
        return GestureMapper.shared.describe(action)
    }
}

// MARK: - Local UI enums

private enum ActionKind: String, CaseIterable, Identifiable {
    case keyMacro
    case runScript

    var id: String { rawValue }

    var title: String {
        switch self {
        case .keyMacro: return "Key Macro"
        case .runScript: return "Script"
        }
    }
}

private enum ModifierKey: String, CaseIterable, Identifiable {
    case command
    case shift
    case option
    case control

    var id: String { rawValue }

    var title: String {
        switch self {
        case .command: return "⌘ Cmd"
        case .shift: return "⇧ Shift"
        case .option: return "⌥ Opt"
        case .control: return "⌃ Ctrl"
        }
    }

    var flag: UInt16 {
        switch self {
        case .command: return ModifierMask.command.rawValue
        case .shift: return ModifierMask.shift.rawValue
        case .option: return ModifierMask.option.rawValue
        case .control: return ModifierMask.control.rawValue
        }
    }
}
