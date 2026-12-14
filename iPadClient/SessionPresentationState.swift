import Foundation
import VPadProtocol

enum HostPermissionStatus: String, Equatable, Sendable {
    case unknown
    case checking
    case trusted
    case denied
    case reportTimedOut
}

enum SessionRecoveryAction: Equatable, Sendable {
    case none
    case scanPairingCode
    case openConnectionOptions
    case showAccessibilitySteps
    case retryConnection
    case checkPermissionsAgain

    var title: String? {
        switch self {
        case .none: return nil
        case .scanPairingCode: return "Scan pairing code"
        case .openConnectionOptions: return "Connection options"
        case .showAccessibilitySteps: return "Show steps"
        case .retryConnection: return "Retry"
        case .checkPermissionsAgain: return "Check again"
        }
    }
}

enum SessionSurfaceMode: Equatable, Sendable {
    case firstLaunch
    case workspace
}

enum PairingRecordState: Equatable, Sendable {
    case saved
    case temporarySession
    case unpaired

    var badgeTitle: String {
        switch self {
        case .saved: return "Paired"
        case .temporarySession: return "This session only"
        case .unpaired: return "Unpaired"
        }
    }
}

enum SessionStatusKind: Equatable, Sendable {
    case unpaired
    case connecting
    case checkingPermissions
    case ready
    case keyboardPaused
    case accessibilityDenied
    case permissionTimeout
    case reconnecting
    case hostBusy
    case pairingRequired
    case unsupportedVersion
    case unreachable
}

struct SessionPresentationInput: Equatable, Sendable {
    var connectionState: VPadConnectionState
    var transportMode: TransportMode
    var activeRoute: ActiveTransportRoute = .unknown
    var pairedMacName: String?
    var activePeerName: String?
    var pendingPairingName: String?
    var hasPairedProfile: Bool
    var hasCompletedWorkingSession: Bool
    var permissionStatus: HostPermissionStatus
    var isReconnectTimedOut: Bool = false
    var isKeyboardBlockingInput: Bool = false
    var lastProtocolErrorCode: ProtocolErrorCode?
    var lastError: String?
}

struct SessionPresentationState: Equatable, Sendable {
    var surfaceMode: SessionSurfaceMode
    var statusKind: SessionStatusKind
    var pairingRecordState: PairingRecordState
    var activeRouteLabel: String
    var connectionBadge: String
    var headline: String
    var detail: String
    var statusReason: String
    var deviceDisplayName: String
    var accessibilitySummary: String
    var primaryAction: SessionRecoveryAction
    var secondaryAction: SessionRecoveryAction
    var isRemoteInputAllowed: Bool

    static func derive(from input: SessionPresentationInput) -> SessionPresentationState {
        let knownName = nonEmpty(input.pendingPairingName)
            ?? nonEmpty(input.activePeerName)
            ?? nonEmpty(input.pairedMacName)
        let deviceName = knownName ?? "Mac"
        let resolvedRoute: ActiveTransportRoute = input.activeRoute != .unknown
            ? input.activeRoute
            : fallbackRoute(for: input.transportMode)
        let routeLabel = resolvedRoute.shortLabel
        let stayInFirstLaunch = !input.hasCompletedWorkingSession && !input.hasPairedProfile
        let defaultRecordState: PairingRecordState = input.hasPairedProfile ? .saved : .unpaired

        if let code = input.lastProtocolErrorCode, input.connectionState != .active {
            switch code {
            case .hostBusy:
                return SessionPresentationState(
                    surfaceMode: stayInFirstLaunch ? .firstLaunch : .workspace,
                    statusKind: .hostBusy,
                    pairingRecordState: defaultRecordState,
                    activeRouteLabel: routeLabel,
                    connectionBadge: defaultRecordState.badgeTitle,
                    headline: "This Mac is connected to another iPad",
                    detail: "Disconnect the other iPad on \(deviceName), then try again.",
                    statusReason: "Host busy with another iPad",
                    deviceDisplayName: deviceName,
                    accessibilitySummary: "\(deviceName), \(routeLabel), Mac is connected to another iPad",
                    primaryAction: .retryConnection,
                    secondaryAction: .openConnectionOptions,
                    isRemoteInputAllowed: false
                )
            case .pairingRequired:
                return SessionPresentationState(
                    surfaceMode: stayInFirstLaunch ? .firstLaunch : .workspace,
                    statusKind: .pairingRequired,
                    pairingRecordState: .unpaired,
                    activeRouteLabel: routeLabel,
                    connectionBadge: PairingRecordState.unpaired.badgeTitle,
                    headline: "Pair this Mac again",
                    detail: "On your Mac, open Tactor in the menu bar, choose Pair iPad, and scan the code.",
                    statusReason: "Pairing required",
                    deviceDisplayName: deviceName,
                    accessibilitySummary: "\(deviceName), \(routeLabel), pairing required",
                    primaryAction: .scanPairingCode,
                    secondaryAction: .openConnectionOptions,
                    isRemoteInputAllowed: false
                )
            case .unsupportedVersion:
                return SessionPresentationState(
                    surfaceMode: stayInFirstLaunch ? .firstLaunch : .workspace,
                    statusKind: .unsupportedVersion,
                    pairingRecordState: defaultRecordState,
                    activeRouteLabel: routeLabel,
                    connectionBadge: defaultRecordState.badgeTitle,
                    headline: "Update Tactor to connect",
                    detail: nonEmpty(input.lastError)
                        ?? "The Mac and iPad apps use incompatible protocol versions.",
                    statusReason: "Protocol version mismatch",
                    deviceDisplayName: deviceName,
                    accessibilitySummary: "\(deviceName), \(routeLabel), update required",
                    primaryAction: .openConnectionOptions,
                    secondaryAction: .retryConnection,
                    isRemoteInputAllowed: false
                )
            case .malformedFrame, .cancelled, .internalError:
                break
            }
        }

        switch input.connectionState {
        case .active:
            let activeRecordState: PairingRecordState = input.hasPairedProfile ? .saved : .temporarySession
            switch input.permissionStatus {
            case .trusted:
                if input.isKeyboardBlockingInput {
                    return SessionPresentationState(
                        surfaceMode: .workspace,
                        statusKind: .keyboardPaused,
                        pairingRecordState: activeRecordState,
                        activeRouteLabel: routeLabel,
                        connectionBadge: activeRecordState.badgeTitle,
                        headline: "Keyboard mode · Touch & Pencil paused",
                        detail: "\(deviceName) over \(routeLabel) · On-screen modifiers remain active.",
                        statusReason: "Software keyboard open",
                        deviceDisplayName: deviceName,
                        accessibilitySummary: "\(deviceName), \(routeLabel), keyboard mode active, touch and Pencil paused",
                        primaryAction: .none,
                        secondaryAction: .none,
                        isRemoteInputAllowed: false
                    )
                }

                let detailText = input.hasPairedProfile
                    ? "\(routeLabel) · Ready to input"
                    : "\(routeLabel) · Active for this session (not saved)"
                let reasonText = input.hasPairedProfile
                    ? "Ready to input over \(resolvedRoute.displayName)"
                    : "Active for this session · Pairing not saved"
                return SessionPresentationState(
                    surfaceMode: .workspace,
                    statusKind: .ready,
                    pairingRecordState: activeRecordState,
                    activeRouteLabel: routeLabel,
                    connectionBadge: activeRecordState.badgeTitle,
                    headline: "\(deviceName) ready",
                    detail: detailText,
                    statusReason: reasonText,
                    deviceDisplayName: deviceName,
                    accessibilitySummary: "\(deviceName), \(routeLabel), Ready to input",
                    primaryAction: .none,
                    secondaryAction: input.hasPairedProfile ? .none : .scanPairingCode,
                    isRemoteInputAllowed: true
                )
            case .denied:
                return SessionPresentationState(
                    surfaceMode: .workspace,
                    statusKind: .accessibilityDenied,
                    pairingRecordState: activeRecordState,
                    activeRouteLabel: routeLabel,
                    connectionBadge: activeRecordState.badgeTitle,
                    headline: "Connected · Allow control on \(deviceName)",
                    detail: "Open System Settings → Privacy & Security → Accessibility on \(deviceName) and turn on Tactor.",
                    statusReason: "Accessibility permission required on Mac",
                    deviceDisplayName: deviceName,
                    accessibilitySummary: "\(deviceName), \(routeLabel), Mac Accessibility permission required",
                    primaryAction: .showAccessibilitySteps,
                    secondaryAction: .checkPermissionsAgain,
                    isRemoteInputAllowed: false
                )
            case .reportTimedOut:
                return SessionPresentationState(
                    surfaceMode: .workspace,
                    statusKind: .permissionTimeout,
                    pairingRecordState: activeRecordState,
                    activeRouteLabel: routeLabel,
                    connectionBadge: activeRecordState.badgeTitle,
                    headline: "Connected · Mac permissions not confirmed",
                    detail: "Tactor has not received a permission status from \(deviceName) yet.",
                    statusReason: "Waiting for Mac permission confirmation",
                    deviceDisplayName: deviceName,
                    accessibilitySummary: "\(deviceName), \(routeLabel), Mac permissions not confirmed",
                    primaryAction: .checkPermissionsAgain,
                    secondaryAction: .showAccessibilitySteps,
                    isRemoteInputAllowed: false
                )
            case .checking, .unknown:
                return SessionPresentationState(
                    surfaceMode: .workspace,
                    statusKind: .checkingPermissions,
                    pairingRecordState: activeRecordState,
                    activeRouteLabel: routeLabel,
                    connectionBadge: activeRecordState.badgeTitle,
                    headline: "Connected · Checking permissions",
                    detail: "Waiting for \(deviceName) to confirm Accessibility access.",
                    statusReason: "Checking Mac Accessibility permissions",
                    deviceDisplayName: deviceName,
                    accessibilitySummary: "\(deviceName), \(routeLabel), Checking Mac permissions",
                    primaryAction: .none,
                    secondaryAction: .openConnectionOptions,
                    isRemoteInputAllowed: false
                )
            }

        case .connecting, .handshaking:
            let connectingTitle = knownName.map { "Connecting to \($0)…" } ?? "Connecting to Mac…"
            let stepDetail = input.connectionState == .handshaking
                ? "Verifying pairing and encryption keys."
                : "Looking for your Mac over \(resolvedRoute.displayName)."
            return SessionPresentationState(
                surfaceMode: stayInFirstLaunch ? .firstLaunch : .workspace,
                statusKind: .connecting,
                pairingRecordState: defaultRecordState,
                activeRouteLabel: routeLabel,
                connectionBadge: defaultRecordState.badgeTitle,
                headline: connectingTitle,
                detail: stepDetail,
                statusReason: stepDetail,
                deviceDisplayName: deviceName,
                accessibilitySummary: "\(connectingTitle), \(routeLabel)",
                primaryAction: .openConnectionOptions,
                secondaryAction: .none,
                isRemoteInputAllowed: false
            )

        case .reconnecting:
            if stayInFirstLaunch {
                let connectingTitle = knownName.map { "Connecting to \($0)…" } ?? "Connecting to Mac…"
                return SessionPresentationState(
                    surfaceMode: .firstLaunch,
                    statusKind: .reconnecting,
                    pairingRecordState: defaultRecordState,
                    activeRouteLabel: routeLabel,
                    connectionBadge: defaultRecordState.badgeTitle,
                    headline: connectingTitle,
                    detail: nonEmpty(input.lastError) ?? "Waiting for \(deviceName) to respond.",
                    statusReason: "Waiting for \(deviceName)",
                    deviceDisplayName: deviceName,
                    accessibilitySummary: "\(connectingTitle), \(routeLabel)",
                    primaryAction: .openConnectionOptions,
                    secondaryAction: .retryConnection,
                    isRemoteInputAllowed: false
                )
            }
            if input.isReconnectTimedOut {
                return SessionPresentationState(
                    surfaceMode: .workspace,
                    statusKind: .reconnecting,
                    pairingRecordState: defaultRecordState,
                    activeRouteLabel: routeLabel,
                    connectionBadge: defaultRecordState.badgeTitle,
                    headline: "Can't reach \(deviceName)",
                    detail: "Auto-reconnect timed out. Your pairing is saved; held inputs were released.",
                    statusReason: "Connection lost · Auto-retry timed out",
                    deviceDisplayName: deviceName,
                    accessibilitySummary: "Can't reach \(deviceName), \(routeLabel)",
                    primaryAction: .retryConnection,
                    secondaryAction: .openConnectionOptions,
                    isRemoteInputAllowed: false
                )
            }
            return SessionPresentationState(
                surfaceMode: .workspace,
                statusKind: .reconnecting,
                pairingRecordState: defaultRecordState,
                activeRouteLabel: routeLabel,
                connectionBadge: defaultRecordState.badgeTitle,
                headline: "Reconnecting to \(deviceName)…",
                detail: "Trying \(resolvedRoute.displayName). Held keys and strokes were released.",
                statusReason: "Reconnecting over \(resolvedRoute.displayName)",
                deviceDisplayName: deviceName,
                accessibilitySummary: "Reconnecting to \(deviceName), \(routeLabel)",
                primaryAction: .openConnectionOptions,
                secondaryAction: .none,
                isRemoteInputAllowed: false
            )

        case .disconnected:
            if !input.hasPairedProfile && !input.hasCompletedWorkingSession && input.pendingPairingName == nil {
                return SessionPresentationState(
                    surfaceMode: .firstLaunch,
                    statusKind: .unpaired,
                    pairingRecordState: .unpaired,
                    activeRouteLabel: routeLabel,
                    connectionBadge: PairingRecordState.unpaired.badgeTitle,
                    headline: "Connect your Mac",
                    detail: "On your Mac, open Tactor in the menu bar and choose Pair iPad.",
                    statusReason: "No paired Mac yet",
                    deviceDisplayName: "Not connected",
                    accessibilitySummary: "Connect your Mac, unpaired",
                    primaryAction: .scanPairingCode,
                    secondaryAction: .openConnectionOptions,
                    isRemoteInputAllowed: false
                )
            }

            let reason = nonEmpty(input.lastError)
                ?? "Make sure Tactor is running on \(deviceName) and both devices share a cable or network."
            return SessionPresentationState(
                surfaceMode: stayInFirstLaunch ? .firstLaunch : .workspace,
                statusKind: .unreachable,
                pairingRecordState: defaultRecordState,
                activeRouteLabel: routeLabel,
                connectionBadge: defaultRecordState.badgeTitle,
                headline: "Couldn't reach \(deviceName)",
                detail: reason,
                statusReason: reason,
                deviceDisplayName: deviceName,
                accessibilitySummary: "Disconnected from \(deviceName), \(routeLabel)",
                primaryAction: .retryConnection,
                secondaryAction: .openConnectionOptions,
                isRemoteInputAllowed: false
            )
        }
    }

    private static func fallbackRoute(for mode: TransportMode) -> ActiveTransportRoute {
        switch mode {
        case .automatic: return .wifi
        case .usb: return .usb
        case .direct: return .directIP
        }
    }

    private static func nonEmpty(_ text: String?) -> String? {
        guard let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }
}
