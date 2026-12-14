import AppKit
import Combine
import Darwin
import SwiftUI
import VPadProtocol

private struct LocalIPv4Address: Identifiable {
    let id = UUID()
    let interface: String
    let address: String
}

private func localIPv4Addresses() -> [LocalIPv4Address] {
    var result: [LocalIPv4Address] = []
    var ifaddr: UnsafeMutablePointer<ifaddrs>?
    guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return result }
    defer { freeifaddrs(ifaddr) }

    var pointer: UnsafeMutablePointer<ifaddrs>? = first
    while let current = pointer {
        let interface = current.pointee
        if let address = interface.ifa_addr,
           address.pointee.sa_family == UInt8(AF_INET) {
            let name = String(cString: interface.ifa_name)
            if name != "lo0" {
                var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                let length = socklen_t(address.pointee.sa_len)
                if getnameinfo(address, length, &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                    let bytes = host.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
                    result.append(
                        LocalIPv4Address(
                            interface: name,
                            address: String(decoding: bytes, as: UTF8.self)
                        )
                    )
                }
            }
        }
        pointer = interface.ifa_next
    }
    return result
}

private func appVersionText() -> String {
    let info = Bundle.main.infoDictionary
    let version = info?["CFBundleShortVersionString"] as? String ?? "?"
    let build = info?["CFBundleVersion"] as? String ?? "?"
    return "Tactor \(version) · Build \(build)"
}

// MARK: - UI state

@MainActor
final class HostStatus: ObservableObject {
    @MainActor static let shared = HostStatus()

    @Published var accessibilityGranted = false
    @Published var isTCPListening = false
    @Published var isUDPListening = false
    @Published var connectionState: VPadConnectionState = .disconnected
    @Published var peerDescription: String?
    @Published var activeRouteLabel: String?
    @Published var receivedPackets: UInt64 = 0
    @Published var droppedPackets: UInt64 = 0
    @Published var lastUDPCounter: UInt64?
    @Published var lastUploadName: String?
    @Published var lastUploadStatus: FileStatus?
    @Published var lastError: String?
    @Published var pairedDevices: [PairedDevice] = []
    private var lastAppliedGeneration: UInt64 = 0

    var isConnected: Bool {
        connectionState == .active
    }

    private init() {
        refreshPairedDevices()
    }

    func refreshPairedDevices() {
        pairedDevices = PersistentDeviceAllowlistStore.shared.allDevices()
    }

    func update(stats: SessionStats) {
        receivedPackets = stats.received
        droppedPackets = stats.dropped
        lastUDPCounter = stats.lastUDPCounter
    }

    func setConnectionState(
        _ state: VPadConnectionState,
        peer: String? = nil,
        route: String? = nil,
        generation: UInt64? = nil
    ) {
        if let generation {
            guard generation >= lastAppliedGeneration else { return }
            lastAppliedGeneration = generation
        }
        connectionState = state
        if state == .active {
            peerDescription = peer
            activeRouteLabel = route
            lastError = nil
        } else if state == .disconnected {
            peerDescription = nil
            activeRouteLabel = nil
        }
    }

    func markConnected(peer: String?, route: String? = nil, generation: UInt64? = nil) {
        setConnectionState(.active, peer: peer, route: route, generation: generation)
    }

    func markDisconnected(generation: UInt64? = nil) {
        setConnectionState(.disconnected, generation: generation)
    }

    func recordUpload(name: String, status: FileStatus) {
        lastUploadName = name
        lastUploadStatus = status
    }

    func recordError(_ message: String) {
        lastError = message
    }
}

extension FileStatus {
    var displayName: String {
        switch self {
        case .success: return "success"
        case .checksumMismatch: return "checksum mismatch"
        case .diskError: return "disk error"
        case .cancelled: return "cancelled"
        }
    }
}

// MARK: - App

@main
struct MacHostApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var status = HostStatus.shared
    @StateObject private var accessibility = AccessibilityManager.shared

    var body: some Scene {
        MenuBarExtra {
            HostMenuView(status: status, accessibility: accessibility)
        } label: {
            MenuBarLabel(status: status, accessibility: accessibility)
        }
        .menuBarExtraStyle(.menu)

        Window("Gesture Map", id: GestureMapView.windowID) {
            GestureMapView()
        }
        .defaultSize(width: 760, height: 540)

        Window("Pair iPad", id: "pairing") {
            PairingView()
        }
        .defaultSize(width: 440, height: 640)

        Window("Tablet Mapping", id: AreaMappingView.windowID) {
            AreaMappingView()
        }
        .defaultSize(width: 700, height: 760)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        if ProcessInfo.processInfo.environment["VPAD_DRY_RUN_INJECT"] == "1" {
            let line = "[DRY_RUN] MacHost started with VPAD_DRY_RUN_INJECT=1\n"
            if let data = line.data(using: .utf8) {
                FileHandle.standardOutput.write(data)
                try? FileHandle.standardOutput.synchronize()
            }
        }
        NSApp.setActivationPolicy(.accessory)
        AccessibilityManager.shared.start()
        ActiveAppObserver.shared.start()
        _ = AreaMappingViewModel.shared
        UDPServer.shared.start()
        TCPServer.shared.start()
        HostBeacon.shared.start()
        USBProxy.shared.start()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationWillTerminate(_ notification: Notification) {
        ActiveAppObserver.shared.stop()
        HostBeacon.shared.stop()
        USBProxy.shared.stop()
        TCPServer.shared.stop()
        UDPServer.shared.stop()
    }
}

@MainActor
final class ActiveAppObserver {
    static let shared = ActiveAppObserver()
    private var observers: [NSObjectProtocol] = []

    func start() {
        guard observers.isEmpty else { return }
        let center = NSWorkspace.shared.notificationCenter
        let activateObserver = center.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { notification in
            guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  let bundleID = app.bundleIdentifier else { return }
            TCPServer.shared.broadcastActiveApplication(bundleID)
            Task { @MainActor in
                TCPServer.shared.broadcastRunningApps()
            }
        }
        let launchObserver = center.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification,
            object: nil,
            queue: .main
        ) { _ in
            Task { @MainActor in
                TCPServer.shared.broadcastRunningApps()
            }
        }
        let terminateObserver = center.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification,
            object: nil,
            queue: .main
        ) { _ in
            Task { @MainActor in
                TCPServer.shared.broadcastRunningApps()
            }
        }
        observers = [activateObserver, launchObserver, terminateObserver]
    }

    func stop() {
        for observer in observers {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        observers.removeAll()
    }
}

// MARK: - Menu bar UI

private struct MenuBarLabel: View {
    @ObservedObject var status: HostStatus
    @ObservedObject var accessibility: AccessibilityManager
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Image(systemName: "ipad.and.iphone")
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(indicatorColor)
    }

    private var indicatorColor: Color {
        let palette = MacPalette.resolved(for: colorScheme)
        guard accessibility.isTrusted else { return palette.statusDanger }
        switch status.connectionState {
        case .active: return palette.statusSuccess
        case .handshaking: return palette.energyTip
        case .connecting, .reconnecting: return palette.energyMid
        case .disconnected: return .secondary
        }
    }
}

private struct HostMenuView: View {
    @ObservedObject var status: HostStatus
    @ObservedObject var accessibility: AccessibilityManager
    @Environment(\.openWindow) private var openWindow
    @Environment(\.colorScheme) private var colorScheme

    private var indicatorColor: Color {
        let palette = MacPalette.resolved(for: colorScheme)
        guard accessibility.isTrusted else { return palette.statusDanger }
        switch status.connectionState {
        case .active: return palette.statusSuccess
        case .handshaking: return palette.energyTip
        case .connecting, .reconnecting: return palette.energyMid
        case .disconnected: return .secondary
        }
    }

    private var primaryStatusLine: String {
        if let peer = status.peerDescription, status.isConnected {
            if accessibility.isTrusted {
                let routeSuffix = status.activeRouteLabel.map { " · \($0)" } ?? ""
                return "\(peer) · Ready\(routeSuffix)"
            } else {
                return "Connected to \(peer) — Accessibility required"
            }
        }
        if !accessibility.isTrusted {
            return "Accessibility required before connecting"
        }
        return status.connectionState == .disconnected ? "Waiting for iPad" : status.connectionState.title
    }

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(indicatorColor)
                .frame(width: 8, height: 8)
            Text(primaryStatusLine)
                .font(.headline)
        }

        if accessibility.isTrusted {
            Label("Accessibility: Allowed", systemImage: "checkmark.circle")
                .font(.caption)
        } else if !accessibility.hasPrompted {
            Button("Request Accessibility Access") {
                accessibility.requestAccess()
            }
        } else {
            Button("Open Accessibility Settings") {
                accessibility.openSettings()
            }
        }

        Divider()

        Button("Pair iPad…") {
            openWindow(id: "pairing")
            NSApp.activate(ignoringOtherApps: true)
        }

        Button("Tablet Mapping…") {
            openWindow(id: AreaMappingView.windowID)
            NSApp.activate(ignoringOtherApps: true)
        }

        Button("Gesture Map…") {
            openWindow(id: GestureMapView.windowID)
            NSApp.activate(ignoringOtherApps: true)
        }

        if !status.pairedDevices.isEmpty {
            Menu("Paired Devices (\(status.pairedDevices.count))") {
                ForEach(status.pairedDevices) { device in
                    Menu(device.name) {
                        Button("Forget \(device.name)", role: .destructive) {
                            PersistentDeviceAllowlistStore.shared.forget(identity: device.identityPublicKey)
                            TCPServer.shared.disconnectIfPeerMatches(identityPublicKey: device.identityPublicKey)
                            status.refreshPairedDevices()
                        }
                    }
                }
            }
        }

        Divider()

        Menu("Diagnostics") {
            Text("TCP \(status.isTCPListening ? "listening :8889" : "offline") · UDP \(status.isUDPListening ? "listening :8888" : "offline")")
            if status.isConnected {
                Text("Packets: \(status.receivedPackets) · Dropped: \(status.droppedPackets)")
                if let nonce = status.lastUDPCounter {
                    Text("Last UDP nonce: \(nonce)")
                }
            }
            if let upload = status.lastUploadName {
                Text("Last upload: \(upload) (\(status.lastUploadStatus?.displayName ?? "unknown"))")
            }
            if let error = status.lastError {
                Text("Error: \(error)")
            }

            let addresses = localIPv4Addresses()
            if !addresses.isEmpty {
                Divider()
                Text("Network & Cable IPs")
                ForEach(addresses) { entry in
                    Button("Copy \(entry.address) · \(entry.interface)") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(entry.address, forType: .string)
                    }
                }
            }

            Divider()
            Text(appVersionText())
        }

        Divider()

        Button("Quit Tactor") {
            NSApp.terminate(nil)
        }
    }
}
