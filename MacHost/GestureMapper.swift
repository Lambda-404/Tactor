import CoreGraphics
import Foundation
import os
import VPadProtocol

struct KeyStroke: Codable, Equatable, Sendable {
    var keyCode: UInt16
    var modifiers: UInt16

    init(keyCode: UInt16, modifiers: UInt16 = 0) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }
}

enum GestureAction: Equatable, Sendable {
    case keyMacro([KeyStroke])
    case runScript(path: String, arguments: [String])
}

extension GestureAction: Codable {
    private enum CodingKeys: String, CodingKey {
        case kind
        case strokes
        case path
        case arguments
    }

    private enum Kind: String, Codable {
        case keyMacro
        case runScript
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        switch try container.decode(Kind.self, forKey: .kind) {
        case .keyMacro:
            self = .keyMacro(try container.decode([KeyStroke].self, forKey: .strokes))
        case .runScript:
            self = .runScript(
                path: try container.decode(String.self, forKey: .path),
                arguments: try container.decode([String].self, forKey: .arguments)
            )
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .keyMacro(let strokes):
            try container.encode(Kind.keyMacro, forKey: .kind)
            try container.encode(strokes, forKey: .strokes)
        case .runScript(let path, let arguments):
            try container.encode(Kind.runScript, forKey: .kind)
            try container.encode(path, forKey: .path)
            try container.encode(arguments, forKey: .arguments)
        }
    }
}

/// GestureID → action map persisted as JSON in UserDefaults.
final class GestureMapper: @unchecked Sendable {
    static let shared = GestureMapper()

    private static let storageKey = "vpad.gestureActions"
    private static let namesStorageKey = "vpad.gestureActionNames"
    private static let log = Logger(subsystem: "com.tactor.MacHost", category: "gesture")

    private let lock = NSLock()
    private let defaults: UserDefaults
    private var actions: [UInt16: GestureAction]
    private var actionNames: [UInt16: String]
    private var revision: Int = 1

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.actions = Self.load(defaults: defaults)
        self.actionNames = Self.loadNames(defaults: defaults)
    }

    // MARK: - Store

    func action(for id: UInt16) -> GestureAction? {
        lock.lock()
        defer { lock.unlock() }
        return actions[id]
    }

    func allActions() -> [UInt16: GestureAction] {
        lock.lock()
        defer { lock.unlock() }
        return actions
    }

    func name(for id: UInt16) -> String {
        lock.lock()
        defer { lock.unlock() }
        return resolvedNameLocked(for: id)
    }

    func allNames() -> [UInt16: String] {
        lock.lock()
        defer { lock.unlock() }
        var resolved: [UInt16: String] = [:]
        for id in actions.keys {
            resolved[id] = resolvedNameLocked(for: id)
        }
        return resolved
    }

    @discardableResult
    func replaceAll(_ newActions: [UInt16: GestureAction], names: [UInt16: String]? = nil) -> Bool {
        lock.lock()
        actions = newActions
        if let names {
            var cleaned: [UInt16: String] = [:]
            for (id, name) in names where newActions[id] != nil {
                let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    cleaned[id] = trimmed
                }
            }
            actionNames = cleaned
        } else {
            actionNames = actionNames.filter { newActions[$0.key] != nil }
        }
        revision &+= 1
        let saved = saveLocked()
        lock.unlock()
        if saved && self === Self.shared {
            TCPServer.shared.broadcastGestureCatalog()
        }
        return saved
    }

    @discardableResult
    func resetToDefaults() -> Bool {
        lock.lock()
        actions = Self.makeDefaults()
        actionNames = Self.defaultNames()
        revision &+= 1
        let saved = saveLocked()
        lock.unlock()
        if saved && self === Self.shared {
            TCPServer.shared.broadcastGestureCatalog()
        }
        return saved
    }

    func catalogPayload() -> GestureCatalogPayload {
        lock.lock()
        let entries = actions.keys.sorted().compactMap { id -> GestureCatalogEntry? in
            guard let action = actions[id] else { return nil }
            let kind: String
            switch action {
            case .keyMacro: kind = "keyMacro"
            case .runScript: kind = "runScript"
            }
            return GestureCatalogEntry(
                id: String(id),
                name: resolvedNameLocked(for: id),
                summary: Self.describeAction(action),
                kind: kind
            )
        }
        let rev = revision
        lock.unlock()
        return GestureCatalogPayload(
            revision: rev,
            updatedAtEpochMs: Int64(Date().timeIntervalSince1970 * 1000),
            actions: entries
        )
    }

    private func resolvedNameLocked(for id: UInt16) -> String {
        if let custom = actionNames[id]?.trimmingCharacters(in: .whitespacesAndNewlines), !custom.isEmpty {
            return custom
        }
        if let builtin = Self.defaultNames()[id] {
            return builtin
        }
        if let action = actions[id] {
            return Self.describeAction(action)
        }
        return "Gesture \(id)"
    }

    // MARK: - Execution

    func perform(_ action: GestureAction) {
        switch action {
        case .keyMacro(let strokes):
            let mapped = strokes.map { stroke in
                (CGKeyCode(stroke.keyCode), EventInjector.shared.mapModifiers(stroke.modifiers))
            }
            EventInjector.shared.performKeyStrokes(mapped)
        case .runScript(let path, let arguments):
            Self.runScript(path: path, arguments: arguments)
        }
    }

    func describe(_ action: GestureAction) -> String {
        Self.describeAction(action)
    }

    static func describeAction(_ action: GestureAction) -> String {
        switch action {
        case .keyMacro(let strokes):
            guard !strokes.isEmpty else { return "Key macro (empty)" }
            return strokes.map(describeStroke).joined(separator: " → ")
        case .runScript(let path, let arguments):
            let scriptName = URL(fileURLWithPath: path).lastPathComponent
            if scriptName == "open", arguments.count == 2, arguments[0] == "-a" {
                return "Open \(arguments[1])"
            }
            let suffix = arguments.isEmpty ? "" : " " + arguments.joined(separator: " ")
            return "\(scriptName)\(suffix)"
        }
    }

    static func defaultNames() -> [UInt16: String] {
        [
            VPadConstants.defaultGestureCommandTab: "Switch App",
            VPadConstants.defaultGestureDarkMode: "Toggle Dark Mode",
            VPadConstants.defaultGestureTerminal: "Open Terminal"
        ]
    }

    // MARK: - Defaults

    static func makeDefaults() -> [UInt16: GestureAction] {
        [
            VPadConstants.defaultGestureCommandTab: .keyMacro([
                KeyStroke(keyCode: VPadKeycode.tab, modifiers: ModifierMask.command.rawValue)
            ]),
            VPadConstants.defaultGestureDarkMode: .runScript(
                path: "/usr/bin/osascript",
                arguments: [
                    "-e",
                    "tell application \"System Events\" to tell appearance preferences to set dark mode to not dark mode"
                ]
            ),
            VPadConstants.defaultGestureTerminal: .runScript(
                path: "/usr/bin/open",
                arguments: ["-a", "Terminal"]
            )
        ]
    }

    // MARK: - Persistence

    private static func load(defaults: UserDefaults) -> [UInt16: GestureAction] {
        guard let data = defaults.data(forKey: storageKey) else {
            return makeDefaults()
        }
        do {
            let decoded = try JSONDecoder().decode([String: GestureAction].self, from: data)
            var result: [UInt16: GestureAction] = [:]
            for (key, value) in decoded {
                if let id = UInt16(key) {
                    result[id] = value
                }
            }
            return result.isEmpty ? makeDefaults() : result
        } catch {
            log.error("failed to decode gesture map: \(error.localizedDescription, privacy: .public)")
            return makeDefaults()
        }
    }

    private static func loadNames(defaults: UserDefaults) -> [UInt16: String] {
        guard let data = defaults.data(forKey: namesStorageKey) else {
            return defaultNames()
        }
        do {
            let decoded = try JSONDecoder().decode([String: String].self, from: data)
            var result: [UInt16: String] = [:]
            for (key, value) in decoded {
                if let id = UInt16(key), !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    result[id] = value
                }
            }
            return result.isEmpty ? defaultNames() : result
        } catch {
            return defaultNames()
        }
    }

    private func saveLocked() -> Bool {
        do {
            let encoded: [String: GestureAction] = Dictionary(
                uniqueKeysWithValues: actions.map { (String($0.key), $0.value) }
            )
            let data = try JSONEncoder().encode(encoded)
            defaults.set(data, forKey: Self.storageKey)

            let encodedNames: [String: String] = Dictionary(
                uniqueKeysWithValues: actionNames.map { (String($0.key), $0.value) }
            )
            let namesData = try JSONEncoder().encode(encodedNames)
            defaults.set(namesData, forKey: Self.namesStorageKey)
            return true
        } catch {
            Self.log.error("failed to encode gesture map: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    // MARK: - Script execution

    private static func runScript(path: String, arguments: [String]) {
        guard path.hasPrefix("/"), FileManager.default.isExecutableFile(atPath: path) else {
            log.error("gesture script is not an executable absolute path: \(path, privacy: .public)")
            return
        }

        if ProcessInfo.processInfo.environment["VPAD_DRY_RUN_INJECT"] == "1" {
            let line = "[DRY_RUN] SCRIPT path=\(path) arguments=\(arguments)\n"
            if let data = line.data(using: .utf8) {
                FileHandle.standardOutput.write(data)
            }
            log.notice("VPAD_DRY_RUN SCRIPT path=\(path, privacy: .public) args=\(arguments, privacy: .public)")
            return
        }

        let extensionName = URL(fileURLWithPath: path).pathExtension.lowercased()
        DispatchQueue.global(qos: .utility).async {
            let process = Process()
            if extensionName == "scpt" || extensionName == "applescript" {
                process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
                process.arguments = [path] + arguments
            } else if extensionName == "sh" {
                process.executableURL = URL(fileURLWithPath: "/bin/sh")
                process.arguments = [path] + arguments
            } else {
                process.executableURL = URL(fileURLWithPath: path)
                process.arguments = arguments
            }
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            do {
                try process.run()
                process.waitUntilExit()
                if process.terminationStatus != 0 {
                    log.error("gesture script exited with \(process.terminationStatus, privacy: .public)")
                }
            } catch {
                log.error("failed to run gesture script: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    static func describeStroke(_ stroke: KeyStroke) -> String {
        var prefix = ""
        if stroke.modifiers & ModifierMask.control.rawValue != 0 { prefix += "⌃" }
        if stroke.modifiers & ModifierMask.option.rawValue != 0 { prefix += "⌥" }
        if stroke.modifiers & ModifierMask.shift.rawValue != 0 { prefix += "⇧" }
        if stroke.modifiers & ModifierMask.command.rawValue != 0 { prefix += "⌘" }
        if stroke.modifiers & ModifierMask.space.rawValue != 0 { prefix += "Space+" }
        return "\(prefix)\(keyName(for: stroke.keyCode))"
    }

    static func keyName(for keyCode: UInt16) -> String {
        switch keyCode {
        case 0: return "A"
        case 1: return "S"
        case 2: return "D"
        case 3: return "F"
        case 4: return "H"
        case 5: return "G"
        case 6: return "Z"
        case 7: return "X"
        case 8: return "C"
        case 9: return "V"
        case 11: return "B"
        case 12: return "Q"
        case 13: return "W"
        case 14: return "E"
        case 15: return "R"
        case 16: return "Y"
        case 17: return "T"
        case 18: return "1"
        case 19: return "2"
        case 20: return "3"
        case 21: return "4"
        case 22: return "6"
        case 23: return "5"
        case 24: return "="
        case 25: return "9"
        case 26: return "7"
        case 27: return "-"
        case 28: return "8"
        case 29: return "0"
        case 30: return "]"
        case 31: return "O"
        case 32: return "U"
        case 33: return "["
        case 34: return "I"
        case 35: return "P"
        case 36: return "Return"
        case 37: return "L"
        case 38: return "J"
        case 39: return "'"
        case 40: return "K"
        case 41: return ";"
        case 42: return "\\"
        case 43: return ","
        case 44: return "/"
        case 45: return "N"
        case 46: return "M"
        case 47: return "."
        case 48: return "Tab"
        case 49: return "Space"
        case 50: return "`"
        case 51: return "Delete"
        case 53: return "Esc"
        case 96: return "F5"
        case 97: return "F6"
        case 98: return "F7"
        case 99: return "F3"
        case 100: return "F8"
        case 101: return "F9"
        case 103: return "F11"
        case 109: return "F10"
        case 111: return "F12"
        case 115: return "Home"
        case 116: return "Page Up"
        case 117: return "Forward Delete"
        case 118: return "F4"
        case 119: return "End"
        case 120: return "F2"
        case 121: return "Page Down"
        case 122: return "F1"
        case 123: return "←"
        case 124: return "→"
        case 125: return "↓"
        case 126: return "↑"
        default: return "Key \(keyCode)"
        }
    }
}
