import Combine
import CoreGraphics
import Foundation
import VPadProtocol

enum TransportMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case automatic
    case usb
    case direct

    var id: String { rawValue }

    var title: String {
        switch self {
        case .automatic: return "Automatic · Bonjour"
        case .usb: return "USB Cable"
        case .direct: return "Cable / Direct IP"
        }
    }

    var detail: String {
        switch self {
        case .automatic:
            return "Discovers the Mac over Wi-Fi, AWDL or any shared network."
        case .usb:
            return "Raw USB-C tunnel through usbmuxd; no Wi-Fi, IP or network interface."
        case .direct:
            return "Auto-connects over a direct USB-C cable, or to a Mac IP over Ethernet/hotspot."
        }
    }
}

/// Main-actor UI state fed by the TCP client's background callbacks.
@MainActor
final class SessionCoordinator: ObservableObject {
    @Published private(set) var connectionState: VPadConnectionState = .disconnected
    @Published private(set) var transportMode: TransportMode
    @Published private(set) var manualHost: String
    @Published private(set) var peerName: String?
    @Published private(set) var remoteHost: String?
    @Published private(set) var latencyMilliseconds: Double?
    @Published private(set) var udpLatencyMilliseconds: Double?
    @Published private(set) var droppedPackets: UInt64 = 0
    @Published private(set) var lastUDPNonce: UInt64?
    @Published private(set) var uploadName: String?
    @Published private(set) var uploadProgress: Double?
    @Published private(set) var lastFileStatus: FileStatus?
    @Published private(set) var lastError: String?
    @Published private(set) var activeAppBundleID: String?
    @Published private(set) var activeProfile: Profile = .default
    @Published var profileStore: ProfileStore = ProfileStore()
    @Published private(set) var lockedProfileBundleID: String?
    @Published private(set) var hostDisplaySize: CGSize = CGSize(width: 1920, height: 1080)
    @Published private(set) var hostDisplayCount: Int = 1
    @Published private(set) var availableDisplays: [DisplayDescriptor] = []
    @Published private(set) var isHostAccessibilityTrusted: Bool = true
    @Published private(set) var baseAreaMapping: AreaMappingConfiguration
    @Published private(set) var activeAreaMapping: AreaMappingConfiguration = AreaMappingConfiguration()
    @Published private(set) var canvasAspectRatio: Double = 16.0 / 10.0
    @Published private(set) var mappingHighlightTrigger: Int = 0
    @Published private(set) var mappingHighlightLabel: String = ""

    private static let profileStoreKey = "vpad.profileStore"
    private static let lockedProfileKey = "vpad.lockedProfileBundleID"
    private static let baseAreaMappingKey = "vpad.baseAreaMapping.v1"

    private let defaults = UserDefaults.standard
    private var isStarted = false
    private var discoveryStarted = false
    private var isApplyingRemoteMapping = false
    private var directFallbackTask: Task<Void, Never>?
    private var udpPingTask: Task<Void, Never>?
    private var nextUDPPingID: UInt16 = 0
    #if DEBUG
    private var didAutoSmoke = false
    #endif

    init() {
        let defaults = UserDefaults.standard
        var mode = TransportMode(
            rawValue: defaults.string(forKey: "vpad.transportMode") ?? ""
        ) ?? .automatic
        var host = defaults.string(forKey: "vpad.manualHost") ?? ""
        #if DEBUG
        if ProcessInfo.processInfo.environment["VPAD_USB_MODE"] == "1" {
            mode = .usb
            host = ""
        }
        if let directHost = ProcessInfo.processInfo.environment["VPAD_DIRECT_HOST"],
           !directHost.isEmpty {
            mode = .direct
            host = directHost
        }
        #endif
        transportMode = mode
        manualHost = host

        if let data = defaults.data(forKey: Self.profileStoreKey),
           let decoded = try? JSONDecoder().decode(ProfileStore.self, from: data) {
            profileStore = decoded
        }
        if let mappingData = defaults.data(forKey: Self.baseAreaMappingKey),
           let decodedMapping = try? JSONDecoder().decode(AreaMappingConfiguration.self, from: mappingData) {
            baseAreaMapping = decodedMapping
        } else {
            baseAreaMapping = AreaMappingConfiguration()
        }
        lockedProfileBundleID = defaults.string(forKey: Self.lockedProfileKey)
        applyEffectiveProfile()

        TCPFileClient.shared.setEventHandler { [weak self] event in
            Task { @MainActor [weak self] in
                self?.handle(event)
            }
        }
        UDPClient.shared.onRekeyNeeded = {
            TCPFileClient.shared.triggerRekey()
        }
        UDPClient.shared.onPongReceived = { [weak self] clientTs, _, _ in
            let now = mach_absolute_time()
            var info = mach_timebase_info_data_t()
            mach_timebase_info(&info)
            let diff = now > clientTs ? now - clientTs : 0
            let denom = max(info.denom, 1)
            let nanos = Double(diff) * Double(info.numer) / Double(denom)
            let ms = nanos / 1_000_000.0
            Task { @MainActor [weak self] in
                self?.udpLatencyMilliseconds = ms
            }
        }
    }

    var isConnected: Bool {
        connectionState == .active
    }

    func start() {
        guard !isStarted else { return }
        isStarted = true
        connectionState = .connecting
        lastError = nil
        remoteHost = nil
        droppedPackets = 0
        lastUDPNonce = nil
        if transportMode == .usb {
            UDPClient.shared.stop()
            TCPFileClient.shared.startUSB()
        } else {
            TCPFileClient.shared.start(mode: transportMode, host: manualHost)
            UDPClient.shared.start(mode: transportMode, host: manualHost)
        }
        startCableDiscovery()
    }

    func applyConnection(mode: TransportMode, host: String, persist: Bool = true) {
        let trimmed = host.trimmingCharacters(in: .whitespacesAndNewlines)
        if mode == .direct, trimmed.isEmpty {
            lastError = "Enter the Mac IP address for cable/direct mode"
            return
        }
        transportMode = mode
        manualHost = trimmed
        if persist {
            defaults.set(mode.rawValue, forKey: "vpad.transportMode")
            defaults.set(trimmed, forKey: "vpad.manualHost")
        }

        guard isStarted else { return }
        connectionState = .connecting
        peerName = nil
        latencyMilliseconds = nil
        udpLatencyMilliseconds = nil
        isHostAccessibilityTrusted = true
        UDPClient.shared.setPreferredTarget(serviceName: nil, host: nil)
        stopUDPPingLoop()
        droppedPackets = 0
        lastUDPNonce = nil
        lastError = nil
        TCPFileClient.shared.stop()
        UDPClient.shared.stop()
        if mode == .usb {
            TCPFileClient.shared.startUSB()
        } else {
            TCPFileClient.shared.start(mode: mode, host: trimmed)
            UDPClient.shared.start(mode: mode, host: trimmed)
        }
    }

    private func startCableDiscovery() {
        guard !discoveryStarted else { return }
        discoveryStarted = true
        LinkDiscovery.shared.start { [weak self] host in
            Task { @MainActor [weak self] in
                self?.handleCableHost(host)
            }
        }
    }

    private func handleCableHost(_ host: String) {
        guard host.hasPrefix("169.254.") else { return }

        if transportMode == .usb {
            return
        }
        if transportMode == .direct {
            if manualHost.isEmpty {
                applyConnection(mode: .direct, host: host, persist: false)
            }
            return
        }

        // Automatic mode prefers the physical cable when the link-local beacon
        // is present. This is what makes a bare USB-C cable plug-and-play.
        NSLog("VPAD_CABLE_DISCOVERY switching to cable host=%@", host)
        applyConnection(mode: .direct, host: host, persist: false)
    }

    private func scheduleDirectFallback() {
        directFallbackTask?.cancel()
        directFallbackTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard let self, !Task.isCancelled else { return }
            if self.transportMode == .direct,
               self.manualHost.hasPrefix("169.254."),
               !self.isConnected {
                NSLog("VPAD_CABLE_DISCOVERY link lost; falling back to Bonjour")
                self.applyConnection(mode: .automatic, host: "", persist: false)
            }
        }
    }

    func stop() {
        guard isStarted else { return }
        isStarted = false
        directFallbackTask?.cancel()
        directFallbackTask = nil
        stopUDPPingLoop()
        if discoveryStarted {
            LinkDiscovery.shared.stop()
            discoveryStarted = false
        }
        TCPFileClient.shared.stop()
        UDPClient.shared.stop()
        ModifierState.shared.clear()
        connectionState = .disconnected
        isHostAccessibilityTrusted = true
        peerName = nil
        remoteHost = nil
        latencyMilliseconds = nil
        udpLatencyMilliseconds = nil
    }

    func upload(_ url: URL) {
        uploadName = url.lastPathComponent
        uploadProgress = 0
        lastFileStatus = nil
        lastError = nil
        TCPFileClient.shared.uploadFile(at: url)
    }

    func sendShortcut(keyCode: UInt16, modifiers: UInt16) {
        UDPClient.shared.send(VPadPacket.keyShortcut(keyCode: keyCode, modifiers: modifiers))
    }

    func sendKeyboardPress(keyCode: UInt16, phase: Phase, modifiers: UInt16) {
        UDPClient.shared.send(VPadPacket.keyboardPress(keyCode: keyCode, phase: phase, modifiers: modifiers))
    }

    func sendFunctionKey(_ key: FunctionKey) {
        if let custom = actionForFunctionKey(key) {
            executeAction(custom)
        } else {
            sendShortcut(keyCode: key.virtualKeyCode, modifiers: UInt16(key.modifierMask.rawValue))
        }
    }

    func sendSystemAction(_ action: SystemAction) {
        UDPClient.shared.send(VPadPacket.systemAction(action))
    }

    func selectTool(_ tool: String) {
        switch tool.lowercased() {
        case "eraser":
            sendShortcut(keyCode: 14, modifiers: 0) // 'E'
        case "brush":
            sendShortcut(keyCode: 11, modifiers: 0) // 'B'
        default:
            break
        }
    }

    func executeAction(_ action: Action) {
        ActionRunner.execute(action, via: self)
    }

    func actionForFunctionKey(_ key: FunctionKey) -> Action? {
        activeProfile.functionKeyActions[key.rawValue]
    }

    private func handle(_ event: TCPFileClient.Event) {
        switch event {
        case .connecting:
            connectionState = .connecting
            peerName = nil
        case .handshaking:
            connectionState = .handshaking
        case .connected(let peer):
            connectionState = .active
            peerName = peer
            lastError = nil
            directFallbackTask?.cancel()
            directFallbackTask = nil
            applyEffectiveProfile()
            startUDPPingLoopIfNeeded()
            #if DEBUG
            runAutoSmokeIfNeeded()
            #endif
        case .resolvedTarget(let serviceName, let host):
            if let host {
                remoteHost = host
            }
            if transportMode == .automatic {
                UDPClient.shared.setPreferredTarget(serviceName: serviceName, host: host)
            }
        case .reconnecting(let reason):
            connectionState = .reconnecting
            isHostAccessibilityTrusted = true
            UDPClient.shared.setPreferredTarget(serviceName: nil, host: nil)
            peerName = nil
            latencyMilliseconds = nil
            udpLatencyMilliseconds = nil
            stopUDPPingLoop()
            lastError = reason
            if transportMode == .direct, manualHost.hasPrefix("169.254.") {
                scheduleDirectFallback()
            }
        case .remoteAddress(let host):
            remoteHost = host
        case .disconnected(let reason):
            connectionState = .disconnected
            isHostAccessibilityTrusted = true
            UDPClient.shared.setPreferredTarget(serviceName: nil, host: nil)
            peerName = nil
            latencyMilliseconds = nil
            udpLatencyMilliseconds = nil
            stopUDPPingLoop()
            droppedPackets = 0
            lastUDPNonce = nil
            lastError = reason
            if transportMode == .direct, manualHost.hasPrefix("169.254.") {
                scheduleDirectFallback()
            }
        case .handshakeError(let code, let message):
            lastError = message
            isHostAccessibilityTrusted = true
            UDPClient.shared.setPreferredTarget(serviceName: nil, host: nil)
            connectionState = (code == .pairingRequired || code == .unsupportedVersion) ? .disconnected : .reconnecting
        case .latency(let milliseconds):
            latencyMilliseconds = milliseconds
        case .stats(let dropped, let lastNonce):
            droppedPackets = dropped
            lastUDPNonce = lastNonce
        case .fileProgress(let name, let progress):
            uploadName = name
            uploadProgress = progress
        case .fileStatus(let name, let status):
            uploadName = name
            uploadProgress = 1
            lastFileStatus = status
            #if DEBUG
            if ProcessInfo.processInfo.environment["VPAD_AUTO_SMOKE"] == "1" {
                NSLog("VPAD_AUTO_SMOKE file status %d", status.rawValue)
            }
            #endif
            if status != .success {
                lastError = "File transfer: \(status.displayName)"
            }
        case .activeApplication(let bundleID):
            onActiveApplicationChanged(bundleID)
        case .displayMetrics(let payload):
            hostDisplaySize = CGSize(
                width: max(payload.displayWidth, 1),
                height: max(payload.displayHeight, 1)
            )
            hostDisplayCount = max(payload.displayCount, 1)
            availableDisplays = payload.displays
            isHostAccessibilityTrusted = payload.isAccessibilityTrusted

            var synced = payload.effectiveMapping
            synced.tabletAspectRatio = canvasAspectRatio
            let changed = (synced != activeAreaMapping)

            isApplyingRemoteMapping = true
            defer { isApplyingRemoteMapping = false }

            activeAreaMapping = synced
            if payload.isUserOverrideFromMac || (activeProfile.bundleIdentifier == "*" && changed) {
                if activeProfile.bundleIdentifier == "*" {
                    baseAreaMapping = synced
                    if let data = try? JSONEncoder().encode(synced) {
                        defaults.set(data, forKey: Self.baseAreaMappingKey)
                    }
                } else {
                    var updated = activeProfile
                    updated.areaMapping = synced
                    activeProfile = updated
                    profileStore.setProfile(updated)
                    persistProfileStore()
                }
            }
            if payload.isUserOverrideFromMac || changed {
                triggerMappingHighlight(for: synced)
            }
        case .error(let message):
            lastError = message
        }
    }

    #if DEBUG
    private func runAutoSmokeIfNeeded() {
        guard !didAutoSmoke,
              ProcessInfo.processInfo.environment["VPAD_AUTO_SMOKE"] == "1" else {
            return
        }
        didAutoSmoke = true
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("vpad-ipad-smoke.bin")
        do {
            try Data(repeating: 0x42, count: 1_048_576).write(to: url)
        } catch {
            NSLog("VPAD_AUTO_SMOKE file write failed: %@", error.localizedDescription)
            return
        }
        UDPClient.shared.send(VPadPacket.trackpadMove(dx: 0, dy: 0))
        UDPClient.shared.send(VPadPacket.trackpadMove(dx: 0, dy: 0))
        NSLog("VPAD_AUTO_SMOKE uploading %@", url.path)
        upload(url)
    }
    #endif

    func onActiveApplicationChanged(_ bundleID: String) {
        self.activeAppBundleID = bundleID
        applyEffectiveProfile()
    }

    func saveProfile(_ profile: Profile) {
        profileStore.setProfile(profile)
        persistProfileStore()
        applyEffectiveProfile()
    }

    func deleteProfile(bundleIdentifier: String) {
        guard bundleIdentifier != "*" else { return }
        profileStore.removeProfile(bundleIdentifier: bundleIdentifier)
        if lockedProfileBundleID == bundleIdentifier {
            setLockedProfile(nil)
        }
        persistProfileStore()
        applyEffectiveProfile()
    }

    func resetProfiles() {
        profileStore = ProfileStore()
        lockedProfileBundleID = nil
        defaults.removeObject(forKey: Self.profileStoreKey)
        defaults.removeObject(forKey: Self.lockedProfileKey)
        applyEffectiveProfile()
    }

    func setLockedProfile(_ bundleID: String?) {
        lockedProfileBundleID = bundleID
        if let bundleID {
            defaults.set(bundleID, forKey: Self.lockedProfileKey)
        } else {
            defaults.removeObject(forKey: Self.lockedProfileKey)
        }
        applyEffectiveProfile()
    }

    private func startUDPPingLoopIfNeeded() {
        stopUDPPingLoop()
        guard transportMode != .usb else { return }
        udpPingTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self, self.connectionState == .active, self.transportMode != .usb else { break }
                self.nextUDPPingID &+= 1
                UDPClient.shared.sendPing(id: self.nextUDPPingID)
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func stopUDPPingLoop() {
        udpPingTask?.cancel()
        udpPingTask = nil
    }

    private func persistProfileStore() {
        if let data = try? JSONEncoder().encode(profileStore) {
            defaults.set(data, forKey: Self.profileStoreKey)
        }
    }

    var activeTabletNormalizedRect: CGRect {
        let bounds = CGRect(origin: .zero, size: hostDisplaySize)
        return activeAreaMapping.activeTabletRect(for: bounds)
    }

    func updateCanvasAspectRatio(_ ratio: Double) {
        guard ratio.isFinite, ratio > 0.2, ratio < 5.0 else { return }
        guard abs(ratio - canvasAspectRatio) > 0.005 else { return }
        canvasAspectRatio = ratio
        baseAreaMapping.tabletAspectRatio = ratio
        activeAreaMapping.tabletAspectRatio = ratio
        if connectionState == .active {
            sendEffectiveAreaMapping()
        }
    }

    func updateBaseAreaMapping(_ mutate: (inout AreaMappingConfiguration) -> Void) {
        updateActiveAreaMapping(mutate)
    }

    func updateActiveAreaMapping(_ mutate: (inout AreaMappingConfiguration) -> Void) {
        if activeProfile.bundleIdentifier == "*" {
            var next = baseAreaMapping
            mutate(&next)
            next.tabletAspectRatio = canvasAspectRatio
            baseAreaMapping = next
            if let data = try? JSONEncoder().encode(next) {
                defaults.set(data, forKey: Self.baseAreaMappingKey)
            }
            activeAreaMapping = next
            sendEffectiveAreaMapping()
            triggerMappingHighlight(for: next)
        } else {
            var updated = activeProfile
            mutate(&updated.areaMapping)
            updated.areaMapping.tabletAspectRatio = canvasAspectRatio
            activeProfile = updated
            profileStore.setProfile(updated)
            persistProfileStore()
            activeAreaMapping = updated.areaMapping
            sendEffectiveAreaMapping()
            triggerMappingHighlight(for: updated.areaMapping)
        }
    }

    private func triggerMappingHighlight(for mapping: AreaMappingConfiguration) {
        let portionScale = mapping.tabletPortion.map { Int(($0.width * $0.height * 100).rounded()) } ?? 100
        let modeText = mapping.mappingMode == .forceProportions ? "1:1" : "Full"
        let scopeText: String
        switch mapping.screenScope {
        case .allDisplays:
            scopeText = "All Displays"
        case .mainDisplay:
            scopeText = "Main"
        case .specificDisplay:
            if let id = mapping.targetDisplayID,
               let match = availableDisplays.first(where: { $0.displayID == id }) {
                scopeText = match.name
            } else {
                scopeText = "Display"
            }
        }
        let customSuffix = mapping.customRegion != nil ? " · Region" : ""
        mappingHighlightLabel = "Active Area: \(portionScale)% · \(modeText) · \(scopeText)\(customSuffix)"
        mappingHighlightTrigger &+= 1
    }

    private func sendEffectiveAreaMapping() {
        guard !isApplyingRemoteMapping else { return }
        var payload = activeProfile.bundleIdentifier == "*" ? baseAreaMapping : activeProfile.areaMapping
        payload.tabletAspectRatio = canvasAspectRatio
        activeAreaMapping = payload
        TCPFileClient.shared.sendAreaMappingUpdate(payload)
    }

    private func applyEffectiveProfile() {
        let matched: Profile
        if let lockedID = lockedProfileBundleID,
           let locked = profileStore.profiles.first(where: { $0.bundleIdentifier == lockedID }) {
            matched = locked
        } else if let bundleID = activeAppBundleID {
            matched = profileStore.profile(for: bundleID)
        } else {
            matched = profileStore.profile(for: "*")
        }

        activeProfile = matched

        if matched.bundleIdentifier == "*" {
            PencilSettingsStore.shared.profilePressureCurveOverride = nil
            var payload = baseAreaMapping
            payload.tabletAspectRatio = canvasAspectRatio
            activeAreaMapping = payload
            TCPFileClient.shared.sendAreaMappingUpdate(payload)
        } else {
            PencilSettingsStore.shared.profilePressureCurveOverride = matched.pressureCurve
            var payload = matched.areaMapping
            payload.tabletAspectRatio = canvasAspectRatio
            activeAreaMapping = payload
            TCPFileClient.shared.sendAreaMappingUpdate(payload)
        }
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

extension SessionCoordinator: ActionDispatcher {}
