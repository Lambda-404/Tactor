import Combine
import CoreGraphics
import Foundation
import VPadProtocol

/// Main-actor UI state fed by the TCP client's background callbacks.
@MainActor
final class SessionCoordinator: ObservableObject {
    @Published private(set) var connectionState: VPadConnectionState = .disconnected
    @Published private(set) var transportMode: TransportMode
    @Published private(set) var activeTransportRoute: ActiveTransportRoute = .unknown
    @Published private(set) var manualHost: String
    @Published private(set) var peerName: String?
    @Published private(set) var lastKnownPeerName: String?
    @Published private(set) var remoteHost: String?
    @Published private(set) var latencyMilliseconds: Double?
    @Published private(set) var udpLatencyMilliseconds: Double?
    @Published private(set) var droppedPackets: UInt64 = 0
    @Published private(set) var lastUDPNonce: UInt64?
    @Published private(set) var usbCableDetected: Bool = false
    @Published private(set) var isReconnectTimedOut: Bool = false
    @Published private(set) var isKeyboardBlockingInput: Bool = false
    @Published private(set) var recentDisconnectCount: Int = 0
    @Published private(set) var lastDisconnectDate: Date?
    @Published private(set) var telemetryWindowStart: Date?
    @Published private(set) var uploadName: String?
    @Published private(set) var uploadProgress: Double?
    @Published private(set) var lastFileStatus: FileStatus?
    @Published private(set) var fileTransferError: String?
    @Published private(set) var fileTransferErrorFileName: String?
    @Published private(set) var lastError: String?
    @Published private(set) var lastProtocolErrorCode: ProtocolErrorCode?
    @Published private(set) var lastConnectionDiagnostic: String?
    @Published private(set) var activeAppBundleID: String?
    @Published private(set) var activeProfile: Profile = .default
    @Published var profileStore: ProfileStore = ProfileStore()
    @Published private(set) var lockedProfileBundleID: String?
    @Published private(set) var hostDisplaySize: CGSize = CGSize(width: 1920, height: 1080)
    @Published private(set) var hostDisplayCount: Int = 1
    @Published private(set) var availableDisplays: [DisplayDescriptor] = []
    @Published private(set) var hostPermissionStatus: HostPermissionStatus = .unknown
    @Published private(set) var hasCompletedWorkingSession: Bool = false
    @Published private(set) var pendingPairingName: String?
    @Published private(set) var pairingNotice: String?
    @Published private(set) var baseAreaMapping: AreaMappingConfiguration
    @Published private(set) var activeAreaMapping: AreaMappingConfiguration = AreaMappingConfiguration()
    @Published private(set) var canvasAspectRatio: Double = 16.0 / 10.0
    @Published private(set) var mappingHighlightTrigger: Int = 0
    @Published private(set) var mappingHighlightLabel: String = ""
    @Published private(set) var profileDeltaMessage: String?
    @Published private(set) var macGestureCatalog: [GestureCatalogEntry] = []
    @Published private(set) var lastGestureCatalogSync: Date?
    @Published private(set) var macRunningApps: [MacAppDescriptor] = []

    enum ProfileOverrideDomain {
        case pressureCurve
        case areaMapping
        case pencilSqueeze
        case pencilDoubleTap
    }

    private static let profileStoreKey = "vpad.profileStore"
    private static let lockedProfileKey = "vpad.lockedProfileBundleID"
    private static let baseAreaMappingKey = "vpad.baseAreaMapping.v1"
    private static let cachedCatalogKey = "vpad.macGestureCatalog.v1"
    private static let cachedCatalogSyncKey = "vpad.macGestureCatalogSyncAt.v1"

    private let defaults = UserDefaults.standard
    private var isStarted = false
    private var didBootstrap = false
    private var discoveryStarted = false
    private var isApplyingRemoteMapping = false
    private var isStylusStrokeActive = false
    private var pendingProfileSyncAfterStroke = false
    private var profileDeltaClearTask: Task<Void, Never>?
    private var pairingController = PairingTransactionController()
    private var pairingTimeoutTask: Task<Void, Never>?
    private var permissionReportTimeoutTask: Task<Void, Never>?
    private var reconnectEscalationTask: Task<Void, Never>?
    private var directFallbackTask: Task<Void, Never>?
    private var activeCableHost: String?
    private var udpPingTask: Task<Void, Never>?
    private var nextUDPPingID: UInt16 = 0
    #if DEBUG
    private var didAutoSmoke = false
    private var offlinePreviewIgnoreStoredProfile = false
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
        lastKnownPeerName = PairingProfileStore.shared.profile?.name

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
        if let catalogData = defaults.data(forKey: Self.cachedCatalogKey),
           let decodedCatalog = try? JSONDecoder().decode([GestureCatalogEntry].self, from: catalogData) {
            macGestureCatalog = decodedCatalog
            lastGestureCatalogSync = defaults.object(forKey: Self.cachedCatalogSyncKey) as? Date
        }
        lockedProfileBundleID = defaults.string(forKey: Self.lockedProfileKey)
        applyEffectiveProfile()

        TCPFileClient.shared.setEventHandler { [weak self] attemptID, event in
            Task { @MainActor [weak self] in
                self?.handle(attemptID: attemptID, event: event)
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
                guard let self, self.connectionState == .active else { return }
                self.udpLatencyMilliseconds = ms
            }
        }
    }

    var isConnected: Bool {
        connectionState == .active
    }

    var isHostAccessibilityTrusted: Bool {
        hostPermissionStatus == .trusted
    }

    var canAcceptRemoteInput: Bool {
        presentationState.isRemoteInputAllowed
    }

    var presentationState: SessionPresentationState {
        #if DEBUG
        let storedProfile = offlinePreviewIgnoreStoredProfile ? nil : PairingProfileStore.shared.profile
        #else
        let storedProfile = PairingProfileStore.shared.profile
        #endif
        return SessionPresentationState.derive(
            from: SessionPresentationInput(
                connectionState: connectionState,
                transportMode: transportMode,
                activeRoute: activeTransportRoute,
                pairedMacName: lastKnownPeerName ?? storedProfile?.name,
                activePeerName: peerName,
                pendingPairingName: pendingPairingName,
                hasPairedProfile: storedProfile != nil,
                hasCompletedWorkingSession: hasCompletedWorkingSession,
                permissionStatus: hostPermissionStatus,
                isReconnectTimedOut: isReconnectTimedOut,
                isKeyboardBlockingInput: isKeyboardBlockingInput,
                lastProtocolErrorCode: lastProtocolErrorCode,
                lastError: lastError
            )
        )
    }

    func setKeyboardBlockingInput(_ isBlocking: Bool) {
        if isKeyboardBlockingInput != isBlocking {
            isKeyboardBlockingInput = isBlocking
        }
    }

    func bootstrapSessionIfNeeded() {
        guard !didBootstrap else { return }
        didBootstrap = true

        #if DEBUG
        let env = ProcessInfo.processInfo.environment
        if env["VPAD_OFFLINE_PREVIEW"] == "1" {
            if let previewState = env["VPAD_PREVIEW_STATE"] {
                applyOfflinePreviewState(previewState)
            } else {
                let workspaceHookKeys = [
                    "VPAD_SHOW_RADIAL",
                    "VPAD_SHOW_CONNECTION",
                    "VPAD_SHOW_TOUCHPAD_SETTINGS",
                    "VPAD_SHOW_PENCIL_SETTINGS",
                    "VPAD_SHOW_FUNCTION_KEYS_SETTINGS",
                    "VPAD_SHOW_ABOUT_SETTINGS",
                    "VPAD_SHOW_SETTINGS",
                    "VPAD_SHOW_AREA_MAPPING",
                    "VPAD_SHOW_PRESSURE_CURVE",
                    "VPAD_SHOW_FUNCTION_PAD",
                    "VPAD_SHOW_KEYBOARD"
                ]
                if workspaceHookKeys.contains(where: { env[$0] == "1" }) {
                    applyOfflinePreviewState("connected")
                }
            }
            return
        }
        let hasDebugOverride = env["VPAD_AUTO_SMOKE"] == "1"
            || env["VPAD_USB_MODE"] == "1"
            || !(env["VPAD_DIRECT_HOST"] ?? "").isEmpty
        #else
        let hasDebugOverride = false
        #endif

        if let stored = PairingProfileStore.shared.profile {
            lastKnownPeerName = stored.name
            if transportMode == .direct && manualHost.isEmpty && stored.host != "usb" {
                manualHost = stored.host
            }
            start()
        } else if hasDebugOverride {
            start()
        }
    }

    func start() {
        guard !isStarted else { return }
        isStarted = true
        let attemptID = pairingController.beginRegularAttempt()
        pendingPairingName = nil
        connectionState = .connecting
        activeTransportRoute = transportMode == .usb ? .usb : .unknown
        isReconnectTimedOut = false
        hostPermissionStatus = .unknown
        lastProtocolErrorCode = nil
        lastError = nil
        lastConnectionDiagnostic = nil
        remoteHost = nil
        droppedPackets = 0
        lastUDPNonce = nil
        recentDisconnectCount = 0
        lastDisconnectDate = nil
        telemetryWindowStart = nil
        if transportMode == .usb {
            UDPClient.shared.stop()
            TCPFileClient.shared.startUSB(attemptID: attemptID)
        } else {
            TCPFileClient.shared.start(mode: transportMode, host: manualHost, attemptID: attemptID)
            UDPClient.shared.start(mode: transportMode, host: manualHost)
        }
        startCableDiscovery()
    }

    func beginPairing(with candidate: PairedProfile) {
        let attempt = pairingController.begin(
            candidate: candidate,
            currentProfile: PairingProfileStore.shared.profile,
            currentMode: transportMode,
            currentHost: manualHost
        )
        pairingTimeoutTask?.cancel()
        permissionReportTimeoutTask?.cancel()
        reconnectEscalationTask?.cancel()
        reconnectEscalationTask = nil
        directFallbackTask?.cancel()
        directFallbackTask = nil
        activeCableHost = nil
        stopUDPPingLoop()

        isStarted = true
        transportMode = attempt.targetMode
        manualHost = attempt.targetHost
        activeTransportRoute = attempt.targetMode == .usb ? .usb : .unknown
        isReconnectTimedOut = false
        pendingPairingName = candidate.name
        lastKnownPeerName = candidate.name
        peerName = nil
        remoteHost = nil
        latencyMilliseconds = nil
        udpLatencyMilliseconds = nil
        droppedPackets = 0
        lastUDPNonce = nil
        hostPermissionStatus = .unknown
        lastProtocolErrorCode = nil
        lastError = nil
        lastConnectionDiagnostic = nil
        pairingNotice = nil
        connectionState = .connecting

        UDPClient.shared.setPreferredTarget(serviceName: nil, host: nil)
        TCPFileClient.shared.stop()
        UDPClient.shared.stop()

        if attempt.targetMode == .usb {
            TCPFileClient.shared.startUSB(attemptID: attempt.attemptID, candidateProfile: candidate)
        } else {
            TCPFileClient.shared.start(
                mode: attempt.targetMode,
                host: attempt.targetHost,
                attemptID: attempt.attemptID,
                candidateProfile: candidate
            )
            UDPClient.shared.start(mode: attempt.targetMode, host: attempt.targetHost)
        }
        startCableDiscovery()

        let expectedAttempt = attempt.attemptID
        pairingTimeoutTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(12))
            guard !Task.isCancelled, let self else { return }
            self.failPendingPairing(
                attemptID: expectedAttempt,
                reason: "Timed out connecting to \(candidate.name)."
            )
        }
    }

    func cancelPendingPairing() {
        guard let pending = pairingController.pendingAttempt else { return }
        failPendingPairing(attemptID: pending.attemptID, reason: "Pairing cancelled.")
    }

    private func failPendingPairing(attemptID: UInt64, reason: String) {
        guard let rollback = pairingController.rollbackIfMatching(attemptID: attemptID) else { return }
        pairingTimeoutTask?.cancel()
        pairingTimeoutTask = nil
        pendingPairingName = nil

        transportMode = rollback.previousTransportMode
        manualHost = rollback.previousManualHost
        lastConnectionDiagnostic = reason

        if let previous = rollback.previousProfile {
            lastKnownPeerName = previous.name
            pairingNotice = "\(reason) Kept connection to \(previous.name)."
            restartRegularTransportLocked()
        } else {
            lastKnownPeerName = nil
            lastError = reason
            pairingNotice = reason
            stopTransportOnly()
        }
    }

    func applyConnection(mode: TransportMode, host: String, persist: Bool = true) {
        let trimmed = host.trimmingCharacters(in: .whitespacesAndNewlines)
        if mode == .direct, trimmed.isEmpty {
            lastError = "Enter the Mac IP address for direct IP mode."
            lastConnectionDiagnostic = lastError
            return
        }

        pairingTimeoutTask?.cancel()
        pairingTimeoutTask = nil
        permissionReportTimeoutTask?.cancel()
        permissionReportTimeoutTask = nil
        reconnectEscalationTask?.cancel()
        reconnectEscalationTask = nil
        activeCableHost = nil
        pendingPairingName = nil
        pairingNotice = nil
        isReconnectTimedOut = false

        transportMode = mode
        manualHost = trimmed
        if persist {
            defaults.set(mode.rawValue, forKey: "vpad.transportMode")
            defaults.set(trimmed, forKey: "vpad.manualHost")
        }

        if !isStarted {
            isStarted = true
            startCableDiscovery()
        }
        restartRegularTransportLocked()
    }

    func retryConnection() {
        if !isStarted {
            start()
        } else {
            restartRegularTransportLocked()
        }
    }

    func recheckHostPermissions() {
        guard connectionState == .active else {
            retryConnection()
            return
        }
        hostPermissionStatus = .checking
        schedulePermissionReportTimeout()
        sendEffectiveAreaMapping()
    }

    func forgetPairedMac() {
        pairingTimeoutTask?.cancel()
        pairingTimeoutTask = nil
        permissionReportTimeoutTask?.cancel()
        permissionReportTimeoutTask = nil
        pendingPairingName = nil
        pairingNotice = nil
        PairingProfileStore.shared.clear()
        hasCompletedWorkingSession = false
        lastKnownPeerName = nil
        lastProtocolErrorCode = nil
        lastError = nil
        lastConnectionDiagnostic = nil
        stop()
    }

    func clearFileTransferError() {
        fileTransferError = nil
        fileTransferErrorFileName = nil
    }

    func handleForegroundReturn() {
        guard isStarted else { return }
        if connectionState == .active {
            sendEffectiveAreaMapping()
        } else if PairingProfileStore.shared.profile != nil,
                  connectionState == .disconnected,
                  lastProtocolErrorCode != .pairingRequired,
                  lastProtocolErrorCode != .unsupportedVersion {
            retryConnection()
        }
    }

    private func restartRegularTransportLocked() {
        let attemptID = pairingController.beginRegularAttempt()
        reconnectEscalationTask?.cancel()
        reconnectEscalationTask = nil
        isReconnectTimedOut = false
        connectionState = .connecting
        peerName = nil
        latencyMilliseconds = nil
        udpLatencyMilliseconds = nil
        hostPermissionStatus = .unknown
        lastProtocolErrorCode = nil
        UDPClient.shared.setPreferredTarget(serviceName: nil, host: nil)
        stopUDPPingLoop()
        droppedPackets = 0
        lastUDPNonce = nil
        lastError = nil
        TCPFileClient.shared.stop()
        UDPClient.shared.stop()

        let effectiveMode: TransportMode
        let effectiveHost: String
        if transportMode == .automatic, let cableHost = activeCableHost {
            effectiveMode = .direct
            effectiveHost = cableHost
            activeTransportRoute = .usb
        } else {
            effectiveMode = transportMode
            effectiveHost = manualHost
            activeTransportRoute = (effectiveMode == .usb || effectiveHost.hasPrefix("169.254.")) ? .usb : .unknown
        }

        if effectiveMode == .usb {
            TCPFileClient.shared.startUSB(attemptID: attemptID)
        } else {
            TCPFileClient.shared.start(mode: effectiveMode, host: effectiveHost, attemptID: attemptID)
            UDPClient.shared.start(mode: effectiveMode, host: effectiveHost)
        }
    }

    private func stopTransportOnly() {
        pairingController.invalidateCurrentAttempt()
        reconnectEscalationTask?.cancel()
        reconnectEscalationTask = nil
        directFallbackTask?.cancel()
        directFallbackTask = nil
        activeCableHost = nil
        stopUDPPingLoop()
        TCPFileClient.shared.stop()
        UDPClient.shared.stop()
        ModifierState.shared.clear()
        isStarted = false
        isReconnectTimedOut = false
        isKeyboardBlockingInput = false
        activeTransportRoute = .unknown
        connectionState = .disconnected
        hostPermissionStatus = .unknown
        peerName = nil
        remoteHost = nil
        latencyMilliseconds = nil
        udpLatencyMilliseconds = nil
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
        usbCableDetected = true

        if transportMode == .usb {
            return
        }
        if transportMode == .direct {
            if manualHost.isEmpty {
                applyConnection(mode: .direct, host: host, persist: false)
            }
            return
        }

        // Automatic mode prefers the physical USB-C cable when the link-local beacon
        // is present, without overwriting the user's Automatic preference.
        if activeCableHost == host, (isConnected || connectionState == .connecting || connectionState == .handshaking) {
            return
        }
        NSLog("VPAD_CABLE_DISCOVERY using cable host=%@ while preserving automatic mode", host)
        activeCableHost = host
        if !isStarted {
            isStarted = true
            startCableDiscovery()
        }
        restartRegularTransportLocked()
    }

    private func scheduleDirectFallback() {
        directFallbackTask?.cancel()
        directFallbackTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard let self, !Task.isCancelled else { return }
            if self.activeCableHost != nil, !self.isConnected {
                NSLog("VPAD_CABLE_DISCOVERY link lost; falling back to Bonjour")
                self.activeCableHost = nil
                self.usbCableDetected = false
                self.restartRegularTransportLocked()
            } else if self.transportMode == .direct,
                      self.manualHost.hasPrefix("169.254."),
                      !self.isConnected {
                NSLog("VPAD_CABLE_DISCOVERY link lost; falling back to Bonjour")
                self.usbCableDetected = false
                self.applyConnection(mode: .automatic, host: "", persist: false)
            }
        }
    }

    func stop() {
        guard isStarted else { return }
        isStarted = false
        pairingController.invalidateCurrentAttempt()
        pairingTimeoutTask?.cancel()
        pairingTimeoutTask = nil
        permissionReportTimeoutTask?.cancel()
        permissionReportTimeoutTask = nil
        reconnectEscalationTask?.cancel()
        reconnectEscalationTask = nil
        directFallbackTask?.cancel()
        directFallbackTask = nil
        activeCableHost = nil
        usbCableDetected = false
        stopUDPPingLoop()
        if discoveryStarted {
            LinkDiscovery.shared.stop()
            discoveryStarted = false
        }
        TCPFileClient.shared.stop()
        UDPClient.shared.stop()
        ModifierState.shared.clear()
        connectionState = .disconnected
        activeTransportRoute = .unknown
        isReconnectTimedOut = false
        isKeyboardBlockingInput = false
        hostPermissionStatus = .unknown
        pendingPairingName = nil
        peerName = nil
        remoteHost = nil
        latencyMilliseconds = nil
        udpLatencyMilliseconds = nil
    }

    func upload(_ url: URL) {
        uploadName = url.lastPathComponent
        uploadProgress = 0
        lastFileStatus = nil
        fileTransferError = nil
        fileTransferErrorFileName = nil
        TCPFileClient.shared.uploadFile(at: url)
    }

    func sendShortcut(keyCode: UInt16, modifiers: UInt16) {
        guard canAcceptRemoteInput else { return }
        UDPClient.shared.send(VPadPacket.keyShortcut(keyCode: keyCode, modifiers: modifiers))
    }

    func sendKeyboardPress(keyCode: UInt16, phase: Phase, modifiers: UInt16) {
        guard canAcceptRemoteInput else { return }
        UDPClient.shared.send(VPadPacket.keyboardPress(keyCode: keyCode, phase: phase, modifiers: modifiers))
    }

    func sendFunctionKey(_ key: FunctionKey) {
        guard canAcceptRemoteInput else { return }
        if let custom = actionForFunctionKey(key) {
            executeAction(custom)
        } else {
            sendShortcut(keyCode: key.virtualKeyCode, modifiers: UInt16(key.modifierMask.rawValue))
        }
    }

    func sendSystemAction(_ action: SystemAction) {
        guard canAcceptRemoteInput else { return }
        UDPClient.shared.send(VPadPacket.systemAction(action))
    }

    func selectTool(_ tool: String) {
        guard canAcceptRemoteInput else { return }
        switch tool.lowercased() {
        case "eraser":
            sendShortcut(keyCode: 14, modifiers: 0) // 'E'
        case "brush":
            sendShortcut(keyCode: 11, modifiers: 0) // 'B'
        case "eyedropper":
            sendShortcut(keyCode: 34, modifiers: 0) // 'I'
        default:
            break
        }
    }

    func executeAction(_ action: Action) {
        guard canAcceptRemoteInput else { return }
        ActionRunner.execute(action, via: self)
    }

    func actionForFunctionKey(_ key: FunctionKey) -> Action? {
        activeProfile.functionKeyActions[key.rawValue]
    }

    private func handle(attemptID: UInt64, event: TCPFileClient.Event) {
        guard pairingController.shouldAcceptEvent(attemptID: attemptID) else { return }
        switch event {
        case .connecting:
            connectionState = .connecting
            peerName = nil
            hostPermissionStatus = .unknown
        case .handshaking:
            connectionState = .handshaking
            hostPermissionStatus = .unknown
        case .activeRoute(let route):
            activeTransportRoute = route
            if route == .usb {
                usbCableDetected = true
            }
        case .connected(let peer, let hostIdentityPublicKey):
            pairingTimeoutTask?.cancel()
            pairingTimeoutTask = nil
            reconnectEscalationTask?.cancel()
            reconnectEscalationTask = nil
            isReconnectTimedOut = false
            pendingPairingName = nil
            if telemetryWindowStart == nil {
                telemetryWindowStart = Date()
            }

            if let finalized = pairingController.commitIfMatching(
                attemptID: attemptID,
                hostIdentityPublicKey: hostIdentityPublicKey
            ) {
                PairingProfileStore.shared.save(finalized)
                defaults.set(transportMode.rawValue, forKey: "vpad.transportMode")
                defaults.set(manualHost, forKey: "vpad.manualHost")
                lastKnownPeerName = finalized.name
                pairingNotice = "Connected to \(finalized.name)"
            } else if var stored = PairingProfileStore.shared.profile {
                var needsSave = false
                if stored.hostIdentityPublicKey == nil, let key = hostIdentityPublicKey {
                    stored.hostIdentityPublicKey = key
                    needsSave = true
                }
                if stored.pairingToken != nil {
                    stored.pairingToken = nil
                    needsSave = true
                }
                if needsSave {
                    PairingProfileStore.shared.save(stored)
                }
                lastKnownPeerName = stored.name
            } else {
                lastKnownPeerName = peer
            }

            connectionState = .active
            hasCompletedWorkingSession = true
            peerName = peer
            lastProtocolErrorCode = nil
            lastError = nil
            lastConnectionDiagnostic = nil
            hostPermissionStatus = .checking
            schedulePermissionReportTimeout()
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
            if pairingController.pendingAttempt != nil {
                failPendingPairing(attemptID: attemptID, reason: reason)
                return
            }
            permissionReportTimeoutTask?.cancel()
            permissionReportTimeoutTask = nil
            if connectionState != .reconnecting {
                recentDisconnectCount &+= 1
                lastDisconnectDate = Date()
                scheduleReconnectEscalation()
            }
            connectionState = .reconnecting
            hostPermissionStatus = .unknown
            UDPClient.shared.setPreferredTarget(serviceName: nil, host: nil)
            peerName = nil
            latencyMilliseconds = nil
            udpLatencyMilliseconds = nil
            stopUDPPingLoop()
            lastError = reason
            lastConnectionDiagnostic = reason
            if activeCableHost != nil || (transportMode == .direct && manualHost.hasPrefix("169.254.")) {
                scheduleDirectFallback()
            }
        case .remoteAddress(let host):
            remoteHost = host
        case .disconnected(let reason):
            if pairingController.pendingAttempt != nil {
                failPendingPairing(attemptID: attemptID, reason: reason)
                return
            }
            permissionReportTimeoutTask?.cancel()
            permissionReportTimeoutTask = nil
            reconnectEscalationTask?.cancel()
            reconnectEscalationTask = nil
            isReconnectTimedOut = false
            connectionState = .disconnected
            activeTransportRoute = .unknown
            hostPermissionStatus = .unknown
            macRunningApps = []
            UDPClient.shared.setPreferredTarget(serviceName: nil, host: nil)
            peerName = nil
            latencyMilliseconds = nil
            udpLatencyMilliseconds = nil
            stopUDPPingLoop()
            droppedPackets = 0
            lastUDPNonce = nil
            lastError = reason
            lastConnectionDiagnostic = reason
            if activeCableHost != nil || (transportMode == .direct && manualHost.hasPrefix("169.254.")) {
                scheduleDirectFallback()
            }
        case .handshakeError(let code, let message):
            lastProtocolErrorCode = code
            lastError = message
            lastConnectionDiagnostic = message
            if pairingController.pendingAttempt != nil,
               code == .pairingRequired || code == .unsupportedVersion || code == .hostBusy {
                failPendingPairing(attemptID: attemptID, reason: message)
                return
            }
            permissionReportTimeoutTask?.cancel()
            permissionReportTimeoutTask = nil
            hostPermissionStatus = .unknown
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
            fileTransferError = nil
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
                fileTransferErrorFileName = name
                fileTransferError = "Transfer failed (\(status.displayName))."
            } else {
                fileTransferError = nil
                fileTransferErrorFileName = nil
            }
        case .fileError(let name, let message):
            uploadProgress = nil
            fileTransferErrorFileName = name
            fileTransferError = message
        case .activeApplication(let bundleID):
            onActiveApplicationChanged(bundleID)
        case .displayMetrics(let payload):
            permissionReportTimeoutTask?.cancel()
            permissionReportTimeoutTask = nil
            hostDisplaySize = CGSize(
                width: max(payload.displayWidth, 1),
                height: max(payload.displayHeight, 1)
            )
            hostDisplayCount = max(payload.displayCount, 1)
            availableDisplays = payload.displays
            hostPermissionStatus = payload.isAccessibilityTrusted ? .trusted : .denied

            var synced = payload.effectiveMapping
            synced.tabletAspectRatio = canvasAspectRatio
            let changed = (synced != activeAreaMapping)

            isApplyingRemoteMapping = true
            defer { isApplyingRemoteMapping = false }

            activeAreaMapping = synced
            let overridesArea = activeProfile.effectiveOverrides.areaMapping
            if payload.isUserOverrideFromMac || (!overridesArea && changed) {
                if !overridesArea {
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
        case .gestureCatalog(let payload):
            macGestureCatalog = payload.actions
            let now = Date()
            lastGestureCatalogSync = now
            if let data = try? JSONEncoder().encode(payload.actions) {
                defaults.set(data, forKey: Self.cachedCatalogKey)
            }
            defaults.set(now, forKey: Self.cachedCatalogSyncKey)
        case .runningApps(let payload):
            macRunningApps = payload.apps
            if let front = payload.frontmostBundleIdentifier, !front.isEmpty, activeAppBundleID != front {
                onActiveApplicationChanged(front)
            }
        case .error(let message):
            lastError = message
            lastConnectionDiagnostic = message
        }
    }

    private func schedulePermissionReportTimeout() {
        permissionReportTimeoutTask?.cancel()
        permissionReportTimeoutTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled, let self else { return }
            if self.connectionState == .active && self.hostPermissionStatus == .checking {
                self.hostPermissionStatus = .reportTimedOut
            }
        }
    }

    private func scheduleReconnectEscalation() {
        reconnectEscalationTask?.cancel()
        reconnectEscalationTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(10))
            guard !Task.isCancelled, let self else { return }
            if self.connectionState == .reconnecting {
                self.isReconnectTimedOut = true
            }
        }
    }

    #if DEBUG
    func applyOfflinePreviewState(_ raw: String) {
        offlinePreviewIgnoreStoredProfile = (raw.lowercased() == "unpaired")
        switch raw.lowercased() {
        case "unpaired":
            hasCompletedWorkingSession = false
            pendingPairingName = nil
            lastKnownPeerName = nil
            peerName = nil
            lastProtocolErrorCode = nil
            connectionState = .disconnected
            hostPermissionStatus = .unknown
        case "checking_permissions":
            hasCompletedWorkingSession = true
            lastKnownPeerName = "Mac Studio"
            peerName = "Mac Studio"
            lastProtocolErrorCode = nil
            connectionState = .active
            hostPermissionStatus = .checking
        case "accessibility_denied":
            hasCompletedWorkingSession = true
            lastKnownPeerName = "Mac Studio"
            peerName = "Mac Studio"
            lastProtocolErrorCode = nil
            connectionState = .active
            hostPermissionStatus = .denied
        case "reconnecting":
            hasCompletedWorkingSession = true
            lastKnownPeerName = "Mac Studio"
            peerName = nil
            lastProtocolErrorCode = nil
            connectionState = .reconnecting
            hostPermissionStatus = .unknown
        case "host_busy":
            hasCompletedWorkingSession = true
            lastKnownPeerName = "Mac Studio"
            peerName = nil
            lastProtocolErrorCode = .hostBusy
            connectionState = .disconnected
            hostPermissionStatus = .unknown
        case "pairing_required":
            hasCompletedWorkingSession = true
            lastKnownPeerName = "Mac Studio"
            peerName = nil
            lastProtocolErrorCode = .pairingRequired
            connectionState = .disconnected
            hostPermissionStatus = .unknown
        default: // "connected"
            hasCompletedWorkingSession = true
            lastKnownPeerName = "Mac Studio"
            peerName = "Mac Studio"
            activeTransportRoute = .wifi
            telemetryWindowStart = Date()
            lastProtocolErrorCode = nil
            connectionState = .active
            hostPermissionStatus = .trusted
            latencyMilliseconds = 3.2
            udpLatencyMilliseconds = 1.8
        }
    }
    #endif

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

    func setStylusStrokeActive(_ active: Bool) {
        isStylusStrokeActive = active
        if !active && pendingProfileSyncAfterStroke {
            pendingProfileSyncAfterStroke = false
            applyEffectiveProfile(announceDelta: true)
        }
    }

    func onActiveApplicationChanged(_ bundleID: String) {
        self.activeAppBundleID = bundleID
        if isStylusStrokeActive {
            pendingProfileSyncAfterStroke = true
            return
        }
        applyEffectiveProfile(announceDelta: true)
    }

    func saveProfile(_ profile: Profile) {
        profileStore.setProfile(profile)
        persistProfileStore()
        applyEffectiveProfile()
    }

    func deleteProfile(bundleIdentifier: String) {
        guard bundleIdentifier != "*" else { return }
        profileStore.removeProfile(bundleIdentifier: bundleIdentifier)
        ExpressKeysStore.shared.removeProfileOverride(for: bundleIdentifier)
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
        ExpressKeysStore.shared.pruneOverrides(keepingBundleIDs: Set(profileStore.profiles.map(\.bundleIdentifier)))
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
        let bounds = resolvedTargetDisplayBounds(for: activeAreaMapping)
        return activeAreaMapping.activeTabletRect(for: bounds)
    }

    func resolvedTargetDisplayBounds(for mapping: AreaMappingConfiguration) -> CGRect {
        switch mapping.screenScope {
        case .allDisplays:
            if !availableDisplays.isEmpty {
                var union = CGRect.null
                for d in availableDisplays {
                    let rect = d.frame.cgRect
                    if rect.width > 0 && rect.height > 0 {
                        union = union.isNull ? rect : union.union(rect)
                    }
                }
                if !union.isNull && union.width > 0 && union.height > 0 {
                    return union
                }
            }
            return CGRect(origin: .zero, size: hostDisplaySize)
        case .specificDisplay:
            if let id = mapping.targetDisplayID,
               let match = availableDisplays.first(where: { $0.displayID == id }) {
                return match.frame.cgRect
            }
            if let main = availableDisplays.first(where: { $0.isMain }) {
                return main.frame.cgRect
            }
            return CGRect(origin: .zero, size: hostDisplaySize)
        case .mainDisplay:
            if let main = availableDisplays.first(where: { $0.isMain }) {
                return main.frame.cgRect
            }
            return CGRect(origin: .zero, size: hostDisplaySize)
        }
    }

    func commitAreaMappingDraft(
        _ committed: AreaMappingConfiguration,
        targetProfileBundleID: String
    ) {
        var next = committed
        next.tabletAspectRatio = canvasAspectRatio
        if targetProfileBundleID == "*" {
            baseAreaMapping = next
            if let data = try? JSONEncoder().encode(next) {
                defaults.set(data, forKey: Self.baseAreaMappingKey)
            }
            if activeProfile.bundleIdentifier == "*" {
                activeAreaMapping = next
                sendEffectiveAreaMapping()
                triggerMappingHighlight(for: next)
            }
        } else if var profile = profileStore.profiles.first(where: { $0.bundleIdentifier == targetProfileBundleID }) {
            profile.areaMapping = next
            profileStore.setProfile(profile)
            persistProfileStore()
            if activeProfile.bundleIdentifier == targetProfileBundleID {
                activeProfile = profile
                activeAreaMapping = next
                sendEffectiveAreaMapping()
                triggerMappingHighlight(for: next)
            }
        } else {
            updateActiveAreaMapping { $0 = next }
        }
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
        if !activeProfile.effectiveOverrides.areaMapping {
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

    func effectivePressureCurve(for profile: Profile) -> PressureCurveConfiguration {
        profile.effectiveOverrides.pressureCurve
            ? profile.pressureCurve
            : PencilSettingsStore.shared.settings.pressureCurveConfig
    }

    func effectiveAreaMapping(for profile: Profile) -> AreaMappingConfiguration {
        profile.effectiveOverrides.areaMapping ? profile.areaMapping : baseAreaMapping
    }

    func effectivePencilGestures(for profile: Profile, global: PencilGestureBindings) -> PencilGestureBindings {
        let overrides = profile.effectiveOverrides
        return PencilGestureBindings(
            squeezeAction: overrides.pencilSqueeze ? profile.pencilGestures.squeezeAction : global.squeezeAction,
            doubleTapAction: overrides.pencilDoubleTap ? profile.pencilGestures.doubleTapAction : global.doubleTapAction
        )
    }

    func restoreInheritedField(_ domain: ProfileOverrideDomain, for bundleIdentifier: String) {
        guard bundleIdentifier != "*",
              var profile = profileStore.profiles.first(where: { $0.bundleIdentifier == bundleIdentifier }) else {
            return
        }
        var flags = profile.effectiveOverrides
        switch domain {
        case .pressureCurve:
            flags.pressureCurve = false
            profile.pressureCurve = PencilSettingsStore.shared.settings.pressureCurveConfig
        case .areaMapping:
            flags.areaMapping = false
            profile.areaMapping = baseAreaMapping
        case .pencilSqueeze:
            flags.pencilSqueeze = false
        case .pencilDoubleTap:
            flags.pencilDoubleTap = false
        }
        profile.overrides = flags
        saveProfile(profile)
    }

    private func sendEffectiveAreaMapping() {
        guard !isApplyingRemoteMapping else { return }
        var payload = activeProfile.effectiveOverrides.areaMapping ? activeProfile.areaMapping : baseAreaMapping
        payload.tabletAspectRatio = canvasAspectRatio
        activeAreaMapping = payload
        TCPFileClient.shared.sendAreaMappingUpdate(payload)
    }

    private func applyEffectiveProfile(announceDelta: Bool = false) {
        let previousProfile = activeProfile
        let prevPressure = effectivePressureCurve(for: previousProfile)
        let prevArea = effectiveAreaMapping(for: previousProfile)
        let prevSqueeze = previousProfile.effectiveOverrides.pencilSqueeze ? previousProfile.pencilGestures.squeezeAction : nil
        let prevDoubleTap = previousProfile.effectiveOverrides.pencilDoubleTap ? previousProfile.pencilGestures.doubleTapAction : nil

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
        let nextOverrides = matched.effectiveOverrides

        PencilSettingsStore.shared.profilePressureCurveOverride = nextOverrides.pressureCurve ? matched.pressureCurve : nil

        var payload = nextOverrides.areaMapping ? matched.areaMapping : baseAreaMapping
        payload.tabletAspectRatio = canvasAspectRatio
        activeAreaMapping = payload
        TCPFileClient.shared.sendAreaMappingUpdate(payload)

        if announceDelta && matched.bundleIdentifier != previousProfile.bundleIdentifier {
            let nextPressure = effectivePressureCurve(for: matched)
            let nextArea = effectiveAreaMapping(for: matched)
            let nextSqueeze = nextOverrides.pencilSqueeze ? matched.pencilGestures.squeezeAction : nil
            let nextDoubleTap = nextOverrides.pencilDoubleTap ? matched.pencilGestures.doubleTapAction : nil

            var changes: [String] = []
            if nextPressure != prevPressure {
                changes.append("Pressure: \(nextPressure.preset.title)")
            }
            if nextSqueeze != prevSqueeze {
                if let action = nextSqueeze {
                    changes.append("Squeeze: \(ActionDisplayFormatter.describe(action))")
                } else {
                    changes.append("Squeeze: Global")
                }
            }
            if nextDoubleTap != prevDoubleTap {
                if let action = nextDoubleTap {
                    changes.append("Double-tap: \(ActionDisplayFormatter.describe(action))")
                } else {
                    changes.append("Double-tap: Global")
                }
            }
            if nextArea != prevArea {
                changes.append("Area updated")
            }
            if !changes.isEmpty {
                profileDeltaMessage = "\(matched.name) · " + changes.prefix(2).joined(separator: " · ")
                profileDeltaClearTask?.cancel()
                profileDeltaClearTask = Task { @MainActor [weak self] in
                    try? await Task.sleep(for: .seconds(2.8))
                    guard !Task.isCancelled else { return }
                    self?.profileDeltaMessage = nil
                }
            }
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
