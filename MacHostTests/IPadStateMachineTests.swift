import XCTest
import CoreGraphics
import VPadProtocol

final class IPadStateMachineTests: XCTestCase {

    // MARK: - Phase 1: Session Presentation State-to-Action Mapping

    func testUnpairedIdlePresentsConnectYourMacAndScanAction() {
        let state = SessionPresentationState.derive(
            from: SessionPresentationInput(
                connectionState: .disconnected,
                transportMode: .automatic,
                pairedMacName: nil,
                activePeerName: nil,
                pendingPairingName: nil,
                hasPairedProfile: false,
                hasCompletedWorkingSession: false,
                permissionStatus: .unknown,
                lastProtocolErrorCode: nil,
                lastError: nil
            )
        )
        XCTAssertEqual(state.surfaceMode, .firstLaunch)
        XCTAssertEqual(state.statusKind, .unpaired)
        XCTAssertEqual(state.headline, "Connect your Mac")
        XCTAssertEqual(state.primaryAction, .scanPairingCode)
        XCTAssertEqual(state.secondaryAction, .openConnectionOptions)
        XCTAssertFalse(state.isRemoteInputAllowed)
    }

    func testConnectingDisplaysKnownMacNameAndAllowsConnectionOptions() {
        let state = SessionPresentationState.derive(
            from: SessionPresentationInput(
                connectionState: .connecting,
                transportMode: .direct,
                pairedMacName: "Studio Mac",
                activePeerName: nil,
                pendingPairingName: "Studio Mac",
                hasPairedProfile: false,
                hasCompletedWorkingSession: false,
                permissionStatus: .unknown,
                lastProtocolErrorCode: nil,
                lastError: nil
            )
        )
        XCTAssertEqual(state.surfaceMode, .firstLaunch)
        XCTAssertEqual(state.statusKind, .connecting)
        XCTAssertEqual(state.headline, "Connecting to Studio Mac…")
        XCTAssertEqual(state.primaryAction, .openConnectionOptions)
        XCTAssertFalse(state.isRemoteInputAllowed)
    }

    func testActiveCheckingPermissionsBlocksInputUntilConfirmed() {
        let state = SessionPresentationState.derive(
            from: SessionPresentationInput(
                connectionState: .active,
                transportMode: .automatic,
                pairedMacName: "MacBook Pro",
                activePeerName: "MacBook Pro",
                pendingPairingName: nil,
                hasPairedProfile: true,
                hasCompletedWorkingSession: true,
                permissionStatus: .checking,
                lastProtocolErrorCode: nil,
                lastError: nil
            )
        )
        XCTAssertEqual(state.surfaceMode, .workspace)
        XCTAssertEqual(state.statusKind, .checkingPermissions)
        XCTAssertEqual(state.headline, "Connected · Checking permissions")
        XCTAssertFalse(state.isRemoteInputAllowed)
    }

    func testActiveTrustedAllowsInputAndIncludesReadyToInputAccessibilityCopy() {
        let state = SessionPresentationState.derive(
            from: SessionPresentationInput(
                connectionState: .active,
                transportMode: .usb,
                pairedMacName: "Mac Studio",
                activePeerName: "Mac Studio",
                pendingPairingName: nil,
                hasPairedProfile: true,
                hasCompletedWorkingSession: true,
                permissionStatus: .trusted,
                lastProtocolErrorCode: nil,
                lastError: nil
            )
        )
        XCTAssertEqual(state.surfaceMode, .workspace)
        XCTAssertEqual(state.statusKind, .ready)
        XCTAssertEqual(state.headline, "Mac Studio ready")
        XCTAssertTrue(state.accessibilitySummary.contains("Ready to input"))
        XCTAssertTrue(state.isRemoteInputAllowed)
    }

    func testActiveAccessibilityDeniedShowsAllowControlAndStepsAction() {
        let state = SessionPresentationState.derive(
            from: SessionPresentationInput(
                connectionState: .active,
                transportMode: .automatic,
                pairedMacName: "Mac Studio",
                activePeerName: "Mac Studio",
                pendingPairingName: nil,
                hasPairedProfile: true,
                hasCompletedWorkingSession: true,
                permissionStatus: .denied,
                lastProtocolErrorCode: nil,
                lastError: nil
            )
        )
        XCTAssertEqual(state.surfaceMode, .workspace)
        XCTAssertEqual(state.statusKind, .accessibilityDenied)
        XCTAssertEqual(state.headline, "Connected · Allow control on Mac Studio")
        XCTAssertEqual(state.primaryAction, .showAccessibilitySteps)
        XCTAssertEqual(state.secondaryAction, .checkPermissionsAgain)
        XCTAssertFalse(state.isRemoteInputAllowed)
    }

    func testPermissionTimeoutProvidesRecoverableCheckAgainAction() {
        let state = SessionPresentationState.derive(
            from: SessionPresentationInput(
                connectionState: .active,
                transportMode: .automatic,
                pairedMacName: "Mac Studio",
                activePeerName: "Mac Studio",
                pendingPairingName: nil,
                hasPairedProfile: true,
                hasCompletedWorkingSession: true,
                permissionStatus: .reportTimedOut,
                lastProtocolErrorCode: nil,
                lastError: nil
            )
        )
        XCTAssertEqual(state.statusKind, .permissionTimeout)
        XCTAssertEqual(state.primaryAction, .checkPermissionsAgain)
        XCTAssertEqual(state.secondaryAction, .showAccessibilitySteps)
        XCTAssertFalse(state.isRemoteInputAllowed)
    }

    func testReconnectingAfterWorkingSessionKeepsWorkspaceVisible() {
        let state = SessionPresentationState.derive(
            from: SessionPresentationInput(
                connectionState: .reconnecting,
                transportMode: .automatic,
                pairedMacName: "Mac Studio",
                activePeerName: nil,
                pendingPairingName: nil,
                hasPairedProfile: true,
                hasCompletedWorkingSession: true,
                permissionStatus: .unknown,
                lastProtocolErrorCode: nil,
                lastError: "socket closed"
            )
        )
        XCTAssertEqual(state.surfaceMode, .workspace)
        XCTAssertEqual(state.statusKind, .reconnecting)
        XCTAssertEqual(state.headline, "Reconnecting to Mac Studio…")
        XCTAssertEqual(state.deviceDisplayName, "Mac Studio")
        XCTAssertEqual(state.primaryAction, .openConnectionOptions)
        XCTAssertEqual(state.secondaryAction, .none)
        XCTAssertFalse(state.isRemoteInputAllowed)
    }

    func testHostBusyPairingRequiredAndUnsupportedVersionStates() {
        let busy = SessionPresentationState.derive(
            from: SessionPresentationInput(
                connectionState: .reconnecting,
                transportMode: .automatic,
                pairedMacName: "Studio",
                activePeerName: nil,
                pendingPairingName: nil,
                hasPairedProfile: true,
                hasCompletedWorkingSession: true,
                permissionStatus: .unknown,
                lastProtocolErrorCode: .hostBusy,
                lastError: nil
            )
        )
        XCTAssertEqual(busy.statusKind, .hostBusy)
        XCTAssertEqual(busy.headline, "This Mac is connected to another iPad")
        XCTAssertEqual(busy.primaryAction, .retryConnection)

        let pairingRequired = SessionPresentationState.derive(
            from: SessionPresentationInput(
                connectionState: .disconnected,
                transportMode: .automatic,
                pairedMacName: "Studio",
                activePeerName: nil,
                pendingPairingName: nil,
                hasPairedProfile: true,
                hasCompletedWorkingSession: true,
                permissionStatus: .unknown,
                lastProtocolErrorCode: .pairingRequired,
                lastError: nil
            )
        )
        XCTAssertEqual(pairingRequired.statusKind, .pairingRequired)
        XCTAssertEqual(pairingRequired.headline, "Pair this Mac again")
        XCTAssertEqual(pairingRequired.primaryAction, .scanPairingCode)

        let unsupported = SessionPresentationState.derive(
            from: SessionPresentationInput(
                connectionState: .disconnected,
                transportMode: .automatic,
                pairedMacName: "Studio",
                activePeerName: nil,
                pendingPairingName: nil,
                hasPairedProfile: true,
                hasCompletedWorkingSession: true,
                permissionStatus: .unknown,
                lastProtocolErrorCode: .unsupportedVersion,
                lastError: "Update Tactor on Mac."
            )
        )
        XCTAssertEqual(unsupported.statusKind, .unsupportedVersion)
        XCTAssertEqual(unsupported.headline, "Update Tactor to connect")
        XCTAssertEqual(unsupported.detail, "Update Tactor on Mac.")
    }

    // MARK: - Phase 1: QR Decode & Pairing Transaction Rollback

    func testDecodeDistinguishesValidExpiredAndInvalidPayloads() {
        let key = Data(repeating: 0x11, count: 32)
        let token = Data(repeating: 0x22, count: 16)

        let validPayload = PairingPayloadV2(
            host: "192.168.1.42",
            name: "Desk Mac",
            hostIdentityPublicKey: key,
            pairingToken: token,
            expiresAt: Date().timeIntervalSince1970 + 180
        )
        if case .valid(let profile) = PairingProfileStore.decodeResult(validPayload.encodeToURLString()) {
            XCTAssertEqual(profile.name, "Desk Mac")
            XCTAssertEqual(profile.host, "192.168.1.42")
        } else {
            XCTFail("Expected valid pairing payload")
        }

        let expiredPayload = PairingPayloadV2(
            host: "192.168.1.42",
            name: "Desk Mac",
            hostIdentityPublicKey: key,
            pairingToken: token,
            expiresAt: Date().timeIntervalSince1970 - 10
        )
        XCTAssertEqual(
            PairingProfileStore.decodeResult(expiredPayload.encodeToURLString()),
            .expired(macName: "Desk Mac")
        )

        XCTAssertEqual(
            PairingProfileStore.decodeResult("https://example.com/not-tactor"),
            .invalid
        )
    }

    func testPairingTransactionRejectsStaleCallbacksAndRollsBackCleanly() {
        var controller = PairingTransactionController()
        let previous = PairedProfile(name: "Old Mac", host: "10.0.0.5")
        let candidate1 = PairedProfile(name: "Candidate 1", host: "10.0.0.8", pairingToken: Data([1, 2, 3]))
        let candidate2 = PairedProfile(name: "Candidate 2", host: "usb", pairingToken: Data([4, 5, 6]))

        let attempt1 = controller.begin(
            candidate: candidate1,
            currentProfile: previous,
            currentMode: .automatic,
            currentHost: ""
        )
        XCTAssertEqual(attempt1.targetMode, .direct)
        XCTAssertEqual(attempt1.targetHost, "10.0.0.8")

        let attempt2 = controller.begin(
            candidate: candidate2,
            currentProfile: previous,
            currentMode: .automatic,
            currentHost: ""
        )
        XCTAssertEqual(attempt2.targetMode, .usb)
        XCTAssertEqual(attempt2.targetHost, "")

        // Late callback from superseded attempt1 must be ignored and cannot commit
        XCTAssertFalse(controller.shouldAcceptEvent(attemptID: attempt1.attemptID))
        XCTAssertNil(controller.commitIfMatching(attemptID: attempt1.attemptID, hostIdentityPublicKey: Data([9])))
        XCTAssertNil(controller.rollbackIfMatching(attemptID: attempt1.attemptID))

        // Failure on attempt2 restores original mode/host and preserves previous profile
        let rollback = controller.rollbackIfMatching(attemptID: attempt2.attemptID)
        XCTAssertEqual(rollback?.previousProfile, previous)
        XCTAssertEqual(rollback?.previousTransportMode, .automatic)
        XCTAssertEqual(rollback?.previousManualHost, "")

        // Successful commit clears pairing token and pins host identity key
        let attempt3 = controller.begin(
            candidate: candidate1,
            currentProfile: previous,
            currentMode: .automatic,
            currentHost: ""
        )
        let hostKey = Data(repeating: 0xAA, count: 32)
        let committed = controller.commitIfMatching(attemptID: attempt3.attemptID, hostIdentityPublicKey: hostKey)
        XCTAssertEqual(committed?.name, "Candidate 1")
        XCTAssertEqual(committed?.hostIdentityPublicKey, hostKey)
        XCTAssertNil(committed?.pairingToken)
    }

    // MARK: - Phase 3: Area Mapping Draft vs Committed Boundary

    func testAreaMappingDraftRefreshVsPreservationAndValidation() {
        let d1 = DisplayDescriptor(
            displayID: 101,
            name: "Main Display",
            frame: MappingRegion(x: 0, y: 0, width: 1920, height: 1080),
            isMain: true
        )
        let d2 = DisplayDescriptor(
            displayID: 202,
            name: "Studio Display",
            frame: MappingRegion(x: 1920, y: 0, width: 2560, height: 1440),
            isMain: false
        )

        var state = AreaMappingDraftState(
            targetProfileBundleID: "*",
            targetProfileName: "Default",
            connectedMacName: "MacBook Pro",
            liveMapping: AreaMappingConfiguration(mappingMode: .fullArea, screenScope: .mainDisplay),
            availableDisplays: [d1, d2],
            fallbackDisplaySize: CGSize(width: 1920, height: 1080)
        )

        // Pristine editor adopts external changes automatically
        let externalUpdate = AreaMappingConfiguration(mappingMode: .forceProportions, screenScope: .allDisplays)
        state.handleExternalSync(
            liveMapping: externalUpdate,
            profileBundleID: "*",
            profileName: "Default",
            connectedMacName: "MacBook Pro",
            displays: [d1, d2],
            fallbackDisplaySize: CGSize(width: 1920, height: 1080)
        )
        XCTAssertEqual(state.draft, externalUpdate)
        XCTAssertNil(state.externalNotice)

        // Dirty editor preserves user edits when profile or display topology changes
        state.edit {
            $0.screenScope = .specificDisplay
            $0.targetDisplayID = 202
            $0.tabletPortion = MappingRegion(x: 0, y: 0, width: 1, height: 1)
        }
        state.handleExternalSync(
            liveMapping: externalUpdate,
            profileBundleID: "com.adobe.Photoshop",
            profileName: "Adobe Photoshop",
            connectedMacName: "MacBook Pro",
            displays: [d1], // d2 disconnected
            fallbackDisplaySize: CGSize(width: 1920, height: 1080)
        )
        XCTAssertEqual(state.draft.targetDisplayID, 202)
        XCTAssertEqual(state.externalNotice, .displayTopologyChanged(missingDisplayID: 202))
        XCTAssertNotNil(state.validationError)
        XCTAssertNil(state.normalizedForCommit(canvasAspectRatio: 1.4))

        // Applying disconnected display fallback restores Main Display and clears block
        state.applyDisconnectedDisplayFallback()
        XCTAssertNil(state.validationError)
        let committed = state.normalizedForCommit(canvasAspectRatio: 1.45)
        XCTAssertEqual(committed?.screenScope, .mainDisplay)
        XCTAssertNil(committed?.tabletPortion) // near-100% normalizes to nil
        XCTAssertEqual(committed?.tabletAspectRatio, 1.45)
    }

    // MARK: - Phase 3: Per-Profile ExpressKeys Resolution & Pruning

    func testExpressKeysResolverOverridesAndPruning() {
        let globals = ExpressKeySlot.freshInstallDefaults
        XCTAssertEqual(globals.map(\.label), ["Cmd", "Shift", "Opt", "Undo"])

        // Default "*" ignores overrides
        let overrides: [String: [UUID]] = [
            "com.adobe.Photoshop": [ExpressKeySlot.undoID, ExpressKeySlot.cmdID]
        ]
        let defaultResolved = ExpressKeysLayoutResolver.resolvedSlots(
            globalSlots: globals,
            profileBundleID: "*",
            overrides: overrides
        )
        XCTAssertEqual(defaultResolved.map(\.label), ["Cmd", "Shift", "Opt", "Undo"])

        // App-specific profile receives overridden order & selection
        let psResolved = ExpressKeysLayoutResolver.resolvedSlots(
            globalSlots: globals,
            profileBundleID: "com.adobe.Photoshop",
            overrides: overrides
        )
        XCTAssertEqual(psResolved.map(\.label), ["Undo", "Cmd"])

        // Removing a slot from global prunes it from overrides cleanly
        let afterSlotDelete = ExpressKeysLayoutResolver.pruneRemovedSlot(ExpressKeySlot.undoID, from: overrides)
        XCTAssertEqual(afterSlotDelete["com.adobe.Photoshop"], [ExpressKeySlot.cmdID])

        // Removing the last slot in an override drops the override so it falls back to global
        let afterAllDeleted = ExpressKeysLayoutResolver.pruneRemovedSlot(ExpressKeySlot.cmdID, from: afterSlotDelete)
        XCTAssertNil(afterAllDeleted["com.adobe.Photoshop"])

        let fallbackResolved = ExpressKeysLayoutResolver.resolvedSlots(
            globalSlots: globals,
            profileBundleID: "com.adobe.Photoshop",
            overrides: afterAllDeleted
        )
        XCTAssertEqual(fallbackResolved.map(\.label), ["Cmd", "Shift", "Opt", "Undo"])

        // Removing a profile drops its override
        let afterProfileDelete = ExpressKeysLayoutResolver.pruneRemovedProfile("com.adobe.Photoshop", from: overrides)
        XCTAssertTrue(afterProfileDelete.isEmpty)
    }

    func testTemporaryActiveSessionShowsThisSessionOnlyWithoutContradiction() {
        let state = SessionPresentationState.derive(
            from: SessionPresentationInput(
                connectionState: .active,
                transportMode: .automatic,
                activeRoute: .wifi,
                pairedMacName: nil,
                activePeerName: "Mac mini",
                pendingPairingName: nil,
                hasPairedProfile: false,
                hasCompletedWorkingSession: false,
                permissionStatus: .trusted,
                lastProtocolErrorCode: nil,
                lastError: nil
            )
        )
        XCTAssertEqual(state.surfaceMode, .workspace)
        XCTAssertEqual(state.statusKind, .ready)
        XCTAssertEqual(state.pairingRecordState, .temporarySession)
        XCTAssertEqual(state.connectionBadge, "This session only")
        XCTAssertEqual(state.activeRouteLabel, "Wi-Fi")
        XCTAssertEqual(state.primaryAction, .none)
        XCTAssertEqual(state.secondaryAction, .scanPairingCode)
        XCTAssertTrue(state.isRemoteInputAllowed)
    }

    func testKeyboardPausedAndReconnectTimeoutEscalationAndRoutes() {
        let paused = SessionPresentationState.derive(
            from: SessionPresentationInput(
                connectionState: .active,
                transportMode: .usb,
                activeRoute: .usb,
                pairedMacName: "Mac Studio",
                activePeerName: "Mac Studio",
                pendingPairingName: nil,
                hasPairedProfile: true,
                hasCompletedWorkingSession: true,
                permissionStatus: .trusted,
                isReconnectTimedOut: false,
                isKeyboardBlockingInput: true,
                lastProtocolErrorCode: nil,
                lastError: nil
            )
        )
        XCTAssertEqual(paused.statusKind, .keyboardPaused)
        XCTAssertEqual(paused.activeRouteLabel, "USB")
        XCTAssertFalse(paused.isRemoteInputAllowed)

        let timedOut = SessionPresentationState.derive(
            from: SessionPresentationInput(
                connectionState: .reconnecting,
                transportMode: .direct,
                activeRoute: .directIP,
                pairedMacName: "Mac Studio",
                activePeerName: nil,
                pendingPairingName: nil,
                hasPairedProfile: true,
                hasCompletedWorkingSession: true,
                permissionStatus: .unknown,
                isReconnectTimedOut: true,
                isKeyboardBlockingInput: false,
                lastProtocolErrorCode: nil,
                lastError: nil
            )
        )
        XCTAssertEqual(timedOut.statusKind, .reconnecting)
        XCTAssertEqual(timedOut.headline, "Can't reach Mac Studio")
        XCTAssertEqual(timedOut.activeRouteLabel, "IP")
        XCTAssertEqual(timedOut.primaryAction, .retryConnection)
        XCTAssertEqual(timedOut.secondaryAction, .openConnectionOptions)
        XCTAssertFalse(timedOut.isRemoteInputAllowed)
    }
}
