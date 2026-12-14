import AppKit
import ApplicationServices
import Combine
import Foundation

/// Polls the Accessibility trust state and prompts once on launch.
@MainActor
final class AccessibilityManager: ObservableObject {
    @MainActor static let shared = AccessibilityManager()

    /// `kAXTrustedCheckOptionPrompt` is an imported mutable global and is not
    /// concurrency-safe under Swift 6; its documented string value is used.
    private static let promptOptionKey = "AXTrustedCheckOptionPrompt"

    @Published private(set) var isTrusted: Bool
    @Published private(set) var hasPrompted = false
    private nonisolated static let snapshotLock = NSLock()
    nonisolated(unsafe) private static var _isTrustedSnapshot: Bool = false
    nonisolated static var isTrustedSnapshot: Bool {
        snapshotLock.withLock { _isTrustedSnapshot }
    }
    private var pollTask: Task<Void, Never>?

    private init() {
        let initialTrusted: Bool
        if ProcessInfo.processInfo.environment["VPAD_SKIP_AX_PROMPT"] == "1" {
            initialTrusted = true
        } else {
            initialTrusted = AXIsProcessTrusted()
        }
        isTrusted = initialTrusted
        Self.snapshotLock.withLock { Self._isTrustedSnapshot = initialTrusted }
    }

    func start() {
        guard pollTask == nil else { return }
        refresh()
        if !isTrusted {
            requestAccess()
        }
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1.5))
                if ProcessInfo.processInfo.environment["VPAD_SKIP_AX_PROMPT"] == "1" {
                    self?.apply(true)
                } else {
                    let trusted = AXIsProcessTrusted()
                    self?.apply(trusted)
                }
            }
        }
    }

    func requestAccess() {
        if ProcessInfo.processInfo.environment["VPAD_SKIP_AX_PROMPT"] == "1" {
            return
        }
        guard !hasPrompted else {
            openSettings()
            return
        }
        hasPrompted = true
        let options = [Self.promptOptionKey: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    func openSettings() {
        if ProcessInfo.processInfo.environment["VPAD_SKIP_AX_PROMPT"] == "1" {
            return
        }
        guard let url = URL(
            string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        ) else {
            return
        }
        NSWorkspace.shared.open(url)
    }

    private func refresh() {
        apply(AXIsProcessTrusted())
    }

    private func apply(_ trusted: Bool) {
        Self.snapshotLock.withLock { Self._isTrustedSnapshot = trusted }
        let changed = (isTrusted != trusted)
        if changed {
            isTrusted = trusted
            NSLog("VPAD_ACCESSIBILITY trusted=%d", trusted ? 1 : 0)
        }
        HostStatus.shared.accessibilityGranted = trusted
        if changed {
            TCPServer.shared.broadcastDisplayMetrics(isUserOverrideFromMac: false)
        }
    }
}
