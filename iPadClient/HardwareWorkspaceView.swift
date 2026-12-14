import SwiftUI
import UIKit
import UniformTypeIdentifiers
import VPadProtocol

struct HardwareWorkspaceView: View {
    @ObservedObject var coordinator: SessionCoordinator
    @ObservedObject var pencil: PencilProManager
    let onScanPairingCode: () -> Void
    let onOpenConnectionOptions: () -> Void
    let onShowAccessibilitySteps: () -> Void

    @ObservedObject private var guidedAccess = GuidedAccessMonitor.shared
    @ObservedObject private var expressKeys = ExpressKeysStore.shared

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @AppStorage("vpad.ui.railOnRight") private var railOnRight = false
    @AppStorage("vpad.ui.railCollapsed") private var railCollapsed = false
    @AppStorage("vpad.ui.hasSeenWorkspaceGuide") private var hasSeenWorkspaceGuide = false
    @AppStorage("vpad.ui.hasCompletedFirstTask") private var hasCompletedFirstTask = false
    @AppStorage("vpad.pencil.radialIncludeUndo") private var radialIncludeUndo = false

    @State private var appliedRailOnRight = false
    @State private var canvasHasActiveContacts = false
    @State private var keyboardMode: KeyboardMode = .off
    @State private var dockedKeyboardHeight: CGFloat = 0
    @State private var showAccessoryFunctionKeys = false
    @State private var showSettings = false
    @State private var allowCanvasTestingWhileInspectorOpen = false
    @State private var settingsDeepLink: SettingsCategory? = nil
    @State private var showExpressKeysEditor = false
    @State private var showAreaMappingEditor = false
    @State private var showPressureCurveEditor = false
    @State private var pressureCurveTargetBundleID: String = "*"
    @State private var pressureCurveTargetName: String = "Global Default"
    @State private var pressureCurveInitialConfig: PressureCurveConfiguration = PressureCurveConfiguration()
    @State private var showConnectionPopover = false
    @State private var showFunctionPad = false
    @State private var showFileImporter = false
    @State private var isDropTargeted = false
    @State private var ringMode: TouchRingMode = .brushSize
    @State private var showMappingHighlight = false
    @State private var highlightDismissTask: Task<Void, Never>?
    @State private var radialFeedbackMessage: String?
    @State private var radialFeedbackClearTask: Task<Void, Never>?
    @State private var lastAnnouncedStatusKey: String = ""

    private enum HeaderFocusTarget: Hashable {
        case deviceButton
        case keyboardButton
        case settingsButton
        case moreButton
    }
    @AccessibilityFocusState private var headerFocus: HeaderFocusTarget?
    @State private var lastOpenerControl: HeaderFocusTarget = .settingsButton

    private var palette: TactorPalette {
        TactorPalette.resolved(for: colorScheme, contrast: colorSchemeContrast)
    }

    private var activeSlots: [ExpressKeySlot] {
        expressKeys.resolvedSlots(for: coordinator.activeProfile.bundleIdentifier)
    }

    private var isCanvasInputBlocked: Bool {
        !coordinator.canAcceptRemoteInput
            || keyboardMode == .software
            || pencil.radialMenuCenter != nil
    }

    private var canAcceptKeyboardInput: Bool {
        let kind = coordinator.presentationState.statusKind
        return kind == .ready || kind == .keyboardPaused
    }

    var body: some View {
        GeometryReader { outerGeo in
            let useAnchoredInspector = outerGeo.size.width >= 900 && !dynamicTypeSize.isAccessibilitySize
            let inspectorWidth = min(max(outerGeo.size.width * 0.36, 360), 400)

            ZStack {
                palette.canvasChassis.ignoresSafeArea()

                KeyboardHost(
                    mode: $keyboardMode,
                    isRemoteInputAllowed: canAcceptKeyboardInput
                )
                    .frame(width: 1, height: 1)
                    .opacity(0.01)
                    .allowsHitTesting(false)

                KeyboardMetricsObserver(
                    onDockedHeightChange: { height in
                        #if DEBUG
                        if ProcessInfo.processInfo.environment["VPAD_FAKE_KEYBOARD_HEIGHT"] != nil {
                            return
                        }
                        #endif
                        dockedKeyboardHeight = height
                    },
                    onSystemKeyboardHidden: {
                        if keyboardMode == .software {
                            keyboardMode = .off
                        }
                    }
                )
                .frame(width: 1, height: 1)
                .opacity(0.01)
                .allowsHitTesting(false)

                ScreenEdgeDeferringView(enabled: !guidedAccess.isEnabled)
                    .frame(width: 1, height: 1)
                    .allowsHitTesting(false)

                VStack(spacing: 10) {
                    topHeaderBar

                    workspaceStage(
                        useAnchoredInspector: useAnchoredInspector,
                        inspectorWidth: inspectorWidth
                    )
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 12)

                if keyboardMode == .software {
                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        keyboardAccessory
                            .padding(.horizontal, 20)
                            .padding(.bottom, dockedKeyboardHeight > 0 ? dockedKeyboardHeight + 8 : 12)
                    }
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                    .zIndex(9)
                }

                toastLayer
                dropLayer
            }
            .sheet(
                isPresented: Binding(
                    get: { showSettings && !useAnchoredInspector },
                    set: { next in
                        if !next {
                            closeSettingsAndRestoreFocus()
                        }
                    }
                )
            ) {
                WorkspaceSettingsView(
                    coordinator: coordinator,
                    pencil: pencil,
                    keyboardMode: $keyboardMode,
                    deepLinkCategory: $settingsDeepLink,
                    showExpressKeysEditor: $showExpressKeysEditor,
                    showAreaMappingEditor: $showAreaMappingEditor,
                    showPressureCurveEditor: $showPressureCurveEditor,
                    onScanPairingCode: onScanPairingCode,
                    onOpenConnectionOptions: onOpenConnectionOptions,
                    onShowAccessibilitySteps: onShowAccessibilitySteps,
                    onClose: { closeSettingsAndRestoreFocus() }
                )
            }
        }
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .animation(TactorMotion.resolve(TactorMotion.drawer, reduceMotion: reduceMotion), value: showSettings)
        .animation(TactorMotion.resolve(TactorMotion.enter, reduceMotion: reduceMotion), value: railCollapsed)
        .animation(TactorMotion.resolve(TactorMotion.enter, reduceMotion: reduceMotion), value: appliedRailOnRight)
        .animation(TactorMotion.resolve(TactorMotion.contact, reduceMotion: reduceMotion), value: pencil.radialMenuCenter != nil)
        .animation(TactorMotion.resolve(TactorMotion.enter, reduceMotion: reduceMotion), value: keyboardMode)
        .animation(TactorMotion.resolve(TactorMotion.handoff, reduceMotion: reduceMotion), value: coordinator.connectionState)
        .animation(TactorMotion.resolve(TactorMotion.handoff, reduceMotion: reduceMotion), value: coordinator.hostPermissionStatus)
        .onAppear {
            appliedRailOnRight = railOnRight
            pencil.isRemoteInputAllowed = { [weak coordinator] in
                coordinator?.canAcceptRemoteInput ?? false
            }
            #if DEBUG
            applyDebugPresentationHooks()
            #endif
        }
        .onDisappear {
            releaseAllInputState()
            keyboardMode = .off
            pencil.radialMenuCenter = nil
        }
        .onChange(of: railOnRight) { _, next in
            if !canvasHasActiveContacts {
                appliedRailOnRight = next
            }
        }
        .onChange(of: activeSlots.map(\.id)) { _, _ in
            releaseHeldModifiersOnly()
        }
        .onChange(of: railCollapsed) { _, _ in
            releaseHeldModifiersOnly()
        }
        .onChange(of: coordinator.canAcceptRemoteInput) { _, allowed in
            if !allowed {
                pencil.cancelActiveCanvasInputs()
                releaseAllInputState()
                pencil.radialMenuCenter = nil
                if keyboardMode != .off && !canAcceptKeyboardInput {
                    keyboardMode = .off
                }
            }
        }
        .onChange(of: keyboardMode) { _, next in
            coordinator.setKeyboardBlockingInput(next == .software)
            if next == .software {
                pencil.cancelActiveCanvasInputs()
                releaseHeldModifiersOnly()
                pencil.radialMenuCenter = nil
            } else {
                showAccessoryFunctionKeys = false
                releaseHeldModifiersOnly()
            }
        }
        .onChange(of: coordinator.activeProfile, initial: true) { _, profile in
            let overrides = profile.effectiveOverrides
            pencil.profileSqueezeOverride = overrides.pencilSqueeze ? profile.pencilGestures.squeezeAction : nil
            pencil.profileDoubleTapOverride = overrides.pencilDoubleTap ? profile.pencilGestures.doubleTapAction : nil
        }
        .onChange(of: coordinator.mappingHighlightTrigger) { _, _ in
            highlightDismissTask?.cancel()
            withAnimation(TactorMotion.resolve(TactorMotion.enter, reduceMotion: reduceMotion)) {
                showMappingHighlight = true
            }
            highlightDismissTask = Task { @MainActor in
                try? await Task.sleep(for: .seconds(1.0))
                guard !Task.isCancelled else { return }
                withAnimation(TactorMotion.resolve(TactorMotion.handoff, reduceMotion: reduceMotion)) {
                    showMappingHighlight = false
                }
            }
        }
        .onChange(of: coordinator.presentationState) { _, nextState in
            announceStatusTransitionIfNeeded(nextState)
        }
        .fileImporter(isPresented: $showFileImporter, allowedContentTypes: [.data]) { result in
            if case .success(let url) = result {
                copyAndUpload(url)
            }
        }
        .onDrop(of: [UTType.fileURL], isTargeted: $isDropTargeted) { providers in
            handleDrop(providers)
        }
        .sheet(isPresented: $showFunctionPad) {
            FunctionPadView(coordinator: coordinator)
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showAreaMappingEditor) {
            AreaMappingEditorView(coordinator: coordinator)
        }
        .onChange(of: showPressureCurveEditor) { _, isPresented in
            if isPresented {
                let profile = coordinator.activeProfile
                pressureCurveTargetBundleID = profile.bundleIdentifier
                pressureCurveTargetName = profile.bundleIdentifier == "*" ? "Global Default" : profile.name
                pressureCurveInitialConfig = profile.bundleIdentifier == "*"
                    ? PencilSettingsStore.shared.settings.pressureCurveConfig
                    : profile.pressureCurve
            }
        }
        .sheet(isPresented: $showPressureCurveEditor) {
            PressureCurveSheetView(
                title: "Pressure Curve",
                contextLabel: pressureCurveTargetBundleID == "*"
                    ? "Global Default"
                    : "Profile: \(pressureCurveTargetName)",
                saveButtonTitle: pressureCurveTargetBundleID == "*"
                    ? "Save to Global"
                    : "Save to \(pressureCurveTargetName)",
                initialConfig: pressureCurveInitialConfig,
                canVerifyOnMac: coordinator.canAcceptRemoteInput,
                onVerifySample: { pressure in
                    guard coordinator.canAcceptRemoteInput else { return }
                    UDPClient.shared.send(VPadPacket.stylusStroke(
                        x: 0.5,
                        y: 0.5,
                        pressure: pressure,
                        tiltX: 0,
                        tiltY: 0,
                        rollAngle: 0,
                        phase: .moved,
                        modifiers: 0
                    ))
                },
                onSave: { updatedCurve in
                    if pressureCurveTargetBundleID == "*" {
                        var next = PencilSettingsStore.shared.settings
                        next.pressureCurveConfig = updatedCurve
                        PencilSettingsStore.shared.update(next)
                    } else if var targetProfile = coordinator.profileStore.profiles.first(where: { $0.bundleIdentifier == pressureCurveTargetBundleID }) {
                        targetProfile.pressureCurve = updatedCurve
                        coordinator.saveProfile(targetProfile)
                    }
                }
            )
        }
    }

    // MARK: - Top Header Bar (56 pt)

    private var topHeaderBar: some View {
        HStack(spacing: 10) {
            deviceControlButton

            Spacer(minLength: 8)

            activeProfileHeaderPill

            trailingHeaderControls
        }
        .frame(height: 56)
    }

    private var activeProfileHeaderPill: some View {
        let isPinned = coordinator.lockedProfileBundleID != nil
        return Button {
            openSettings(at: .shortcutsProfiles, opener: .settingsButton)
        } label: {
            HStack(spacing: 6) {
                HardwareLED(
                    color: isPinned ? palette.tactileMid : palette.energyMid,
                    isLit: coordinator.isConnected,
                    size: 6
                )
                Text(coordinator.activeProfile.name)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                if isPinned {
                    Text("Pinned")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(palette.tactileBadgeInk)
                }
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(
                Capsule(style: .continuous)
                    .fill(palette.surfaceElevated)
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(palette.boundary, lineWidth: 1)
                    )
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Active profile \(coordinator.activeProfile.name)\(isPinned ? ", Pinned" : "")")
        .accessibilityHint("Opens Shortcuts and Profiles settings")
    }

    private var deviceControlButton: some View {
        let state = coordinator.presentationState
        let shape = Capsule(style: .continuous)

        return Button {
            lastOpenerControl = .deviceButton
            showConnectionPopover.toggle()
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        } label: {
            HStack(spacing: 8) {
                statusIndicatorGlyph(for: state.statusKind)

                Text(state.deviceDisplayName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Text(transportTag)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        Capsule(style: .continuous)
                            .fill(palette.surfaceRaised)
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(palette.boundary, lineWidth: 1)
                            )
                    )
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .tactorChromeShell(in: shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityFocused($headerFocus, equals: .deviceButton)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(state.accessibilitySummary)
        .accessibilityHint("Opens connection details and diagnostics")
        .popover(isPresented: $showConnectionPopover, arrowEdge: .top) {
            ConnectionDetailsPopover(
                coordinator: coordinator,
                onOpenConnectionSettings: {
                    showConnectionPopover = false
                    openSettings(at: .connection, opener: .deviceButton)
                },
                onScanPairingCode: {
                    showConnectionPopover = false
                    onScanPairingCode()
                },
                onShowAccessibilitySteps: {
                    showConnectionPopover = false
                    onShowAccessibilitySteps()
                }
            )
            .frame(width: 340)
            .onDisappear {
                restoreFocus(to: .deviceButton)
            }
        }
    }

    private var trailingHeaderControls: some View {
        let isKeyboardActive = keyboardMode != .off

        return HStack(spacing: 6) {
            Button {
                lastOpenerControl = .keyboardButton
                if keyboardMode == .off {
                    keyboardMode = .software
                } else {
                    keyboardMode = .off
                }
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            } label: {
                Label("Keyboard", systemImage: isKeyboardActive ? "keyboard.fill" : "keyboard")
                    .labelStyle(.titleAndIcon)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(isKeyboardActive ? palette.inkOnAccent : palette.inkPrimary)
                    .padding(.horizontal, 12)
                    .frame(minWidth: 44, minHeight: 44)
                    .background(
                        Capsule(style: .continuous)
                            .fill(isKeyboardActive ? palette.energyMid : palette.surfaceRaised)
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(isKeyboardActive ? Color.clear : palette.boundary, lineWidth: 1)
                            )
                    )
            }
            .buttonStyle(.plain)
            .accessibilityFocused($headerFocus, equals: .keyboardButton)
            .accessibilityLabel(keyboardMode == .software ? "Hide software keyboard" : "Show software keyboard")

            Button {
                if showSettings {
                    closeSettingsAndRestoreFocus()
                } else {
                    openSettings(at: nil, opener: .settingsButton)
                }
            } label: {
                Label("Settings", systemImage: "slider.horizontal.3")
                    .labelStyle(.titleAndIcon)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(showSettings ? palette.inkOnAccent : palette.inkPrimary)
                    .padding(.horizontal, 12)
                    .frame(minWidth: 44, minHeight: 44)
                    .background(
                        Capsule(style: .continuous)
                            .fill(showSettings ? palette.energyMid : palette.surfaceRaised)
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(showSettings ? Color.clear : palette.boundary, lineWidth: 1)
                            )
                    )
            }
            .buttonStyle(.plain)
            .accessibilityFocused($headerFocus, equals: .settingsButton)
            .accessibilityLabel(showSettings ? "Close Settings" : "Open Settings")

            Menu {
                Button {
                    showFileImporter = true
                } label: {
                    Label("Send File…", systemImage: "arrow.up.doc")
                }

                Button {
                    showFunctionPad = true
                } label: {
                    Label("Function Keys", systemImage: "function")
                }

                Button {
                    railCollapsed.toggle()
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                } label: {
                    Label(
                        railCollapsed ? "Show ExpressKeys" : "Hide ExpressKeys",
                        systemImage: appliedRailOnRight ? "sidebar.right" : "sidebar.left"
                    )
                }

                Button {
                    hasSeenWorkspaceGuide = false
                } label: {
                    Label("Show Workspace Guide", systemImage: "questionmark.circle")
                }

                Divider()

                Button {
                    keyboardMode = (keyboardMode == .hardware) ? .off : .hardware
                } label: {
                    Label(
                        keyboardMode == .hardware ? "Disable Hardware Keyboard" : "Hardware Keyboard Mode",
                        systemImage: keyboardMode == .hardware ? "checkmark" : "keyboard.badge.ellipsis"
                    )
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.title3.weight(.medium))
                    .foregroundStyle(palette.inkPrimary)
                    .frame(width: 44, height: 44)
                    .background(
                        Circle()
                            .fill(palette.surfaceRaised)
                            .overlay(
                                Circle()
                                    .strokeBorder(palette.boundary, lineWidth: 1)
                            )
                    )
            }
            .buttonStyle(.plain)
            .accessibilityFocused($headerFocus, equals: .moreButton)
            .accessibilityLabel("More")
        }
    }

    // MARK: - Main Workspace Stage (Fixed 72 pt Rail Gutter + Authoritative Mounted Canvas)

    private func workspaceStage(
        useAnchoredInspector: Bool,
        inspectorWidth: CGFloat
    ) -> some View {
        let inspectorAlignment: Alignment = appliedRailOnRight ? .leading : .trailing
        let inspectorEdge: Edge = appliedRailOnRight ? .leading : .trailing

        return ZStack(alignment: inspectorAlignment) {
            HStack(spacing: 12) {
                if !appliedRailOnRight {
                    railGutterSlot
                }

                canvasContainer(isAnchoredInspectorOpen: showSettings && useAnchoredInspector)

                if appliedRailOnRight {
                    railGutterSlot
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if showSettings && useAnchoredInspector {
                let drawerShape = RoundedRectangle(cornerRadius: 20, style: .continuous)
                WorkspaceSettingsView(
                    coordinator: coordinator,
                    pencil: pencil,
                    keyboardMode: $keyboardMode,
                    deepLinkCategory: $settingsDeepLink,
                    showExpressKeysEditor: $showExpressKeysEditor,
                    showAreaMappingEditor: $showAreaMappingEditor,
                    showPressureCurveEditor: $showPressureCurveEditor,
                    onScanPairingCode: onScanPairingCode,
                    onOpenConnectionOptions: onOpenConnectionOptions,
                    onShowAccessibilitySteps: onShowAccessibilitySteps,
                    onClose: { closeSettingsAndRestoreFocus() }
                )
                .frame(width: inspectorWidth)
                .frame(maxHeight: .infinity)
                .background(palette.surfaceElevated)
                .clipShape(drawerShape)
                .overlay(
                    drawerShape
                        .strokeBorder(palette.boundaryStrong, lineWidth: 1)
                        .allowsHitTesting(false)
                )
                .shadow(
                    color: Color.black.opacity(palette.isDark ? 0.35 : 0.12),
                    radius: 16,
                    x: appliedRailOnRight ? 6 : -6,
                    y: 4
                )
                .transition(reduceMotion ? .opacity : .move(edge: inspectorEdge).combined(with: .opacity))
                .zIndex(6)
            }
        }
    }

    private var railGutterSlot: some View {
        ZStack {
            if railCollapsed {
                VStack {
                    Spacer()
                    Button {
                        railCollapsed = false
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    } label: {
                        Image(systemName: appliedRailOnRight ? "chevron.left" : "chevron.right")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(palette.inkPrimary)
                            .frame(width: 48, height: 64)
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .tactorChromeShell(in: Capsule(style: .continuous))
                    .accessibilityLabel("Show ExpressKeys")
                    .accessibilityHint("Restores the side ExpressKeys and Touch Ring rail")
                    Spacer()
                }
                .frame(width: 72)
                .transition(.opacity)
            } else {
                sideRailPod
                    .frame(width: 72)
                    .transition(.opacity)
            }
        }
        .frame(width: 72)
        .frame(maxHeight: .infinity)
    }

    private var sideRailPod: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return VStack(spacing: 8) {
            if expressKeys.showTouchRing {
                HardwareTouchRing(mode: $ringMode, diameter: 60, onStep: handleRingStep)
                    .padding(.top, 4)
                HardwareDivider()
                    .padding(.horizontal, 6)
            }

            if !activeSlots.isEmpty {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 6) {
                        ForEach(activeSlots) { slot in
                            StudioExpressKeyPill(slot: slot, coordinator: coordinator)
                        }
                    }
                    .padding(.horizontal, 4)
                }
                .frame(maxHeight: 340)
            }

            Spacer(minLength: 0)

            HardwareDivider()
                .padding(.horizontal, 6)

            VStack(spacing: 6) {
                HardwareKeycapButton(cornerRadius: 10) {
                    showExpressKeysEditor = true
                    openSettings(at: .shortcutsProfiles, opener: .settingsButton)
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                } label: {
                    Image(systemName: "slider.horizontal.2.square")
                        .font(.body.weight(.medium))
                        .foregroundStyle(palette.inkPrimary)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .accessibilityLabel("Customize ExpressKeys")

                HardwareKeycapButton(cornerRadius: 10) {
                    railCollapsed = true
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                } label: {
                    Image(systemName: appliedRailOnRight ? "chevron.right" : "chevron.left")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.inkSecondary)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .accessibilityLabel("Hide ExpressKeys")
            }
            .padding(.horizontal, 4)
        }
        .padding(.vertical, 8)
        .frame(width: 72)
        .tactorChromeShell(in: shape)
    }

    // MARK: - Mounted Authoritative Canvas & Floating Contextual Overlays

    private func canvasContainer(isAnchoredInspectorOpen: Bool) -> some View {
        let canvasShape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        let inspectorBlocksInput = isAnchoredInspectorOpen && !allowCanvasTestingWhileInspectorOpen
        let effectiveInputBlocked = isCanvasInputBlocked || inspectorBlocksInput

        return GeometryReader { geo in
            let maxW = max(geo.size.width, 1)
            let maxH = max(geo.size.height, 1)
            let norm = coordinator.activeTabletNormalizedRect
            let boxW = max(norm.width * maxW, 12)
            let boxH = max(norm.height * maxH, 12)
            let boxX = norm.minX * maxW
            let boxY = norm.minY * maxH

            ZStack(alignment: .topLeading) {
                HardwareCanvasRepresentable(
                    pencil: pencil,
                    palette: palette,
                    reduceMotion: reduceMotion,
                    activeNormalizedRect: coordinator.activeTabletNormalizedRect,
                    isRemoteInputBlocked: effectiveInputBlocked,
                    onActiveContactsChanged: { active in
                        canvasHasActiveContacts = active
                        if !active && appliedRailOnRight != railOnRight {
                            appliedRailOnRight = railOnRight
                        }
                    },
                    onAuthoritativeAspectRatioChanged: { ratio in
                        Task { @MainActor in
                            coordinator.updateCanvasAspectRatio(ratio)
                        }
                    },
                    onPencilDrawingChanged: { drawing in
                        Task { @MainActor in
                            coordinator.setStylusStrokeActive(drawing)
                        }
                    },
                    onFirstUserInput: {
                        Task { @MainActor in
                            if !hasSeenWorkspaceGuide {
                                hasSeenWorkspaceGuide = true
                            }
                            if !hasCompletedFirstTask {
                                hasCompletedFirstTask = true
                            }
                        }
                    },
                    onCalibrateArea: {
                        Task { @MainActor in
                            showAreaMappingEditor = true
                        }
                    }
                )
                .frame(width: maxW, height: maxH)
                .clipShape(canvasShape)
                .overlay(
                    canvasShape
                        .strokeBorder(palette.boundary, lineWidth: 1)
                        .allowsHitTesting(false)
                )
                .tactorIlluminatedRim(
                    in: canvasShape,
                    ramp: .coolEnergy,
                    intensity: isDropTargeted ? 1.0 : 0.0,
                    coreOrigin: UnitPoint(x: 0.5, y: 0.0)
                )

                if !hasSeenWorkspaceGuide
                    && coordinator.canAcceptRemoteInput
                    && keyboardMode != .software
                    && !inspectorBlocksInput {
                    VStack(spacing: 6) {
                        Text("Look at your Mac · Draw inside this frame")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.inkPrimary)
                        Text("Fingers move the cursor anywhere on the pad")
                            .font(.caption)
                            .foregroundStyle(palette.inkSecondary)
                        if pencil.squeezeMode == .radialPalette {
                            Text("Squeeze Apple Pencil for Tool Dial")
                                .font(.caption)
                                .foregroundStyle(palette.energyBadgeInk)
                        }
                    }
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(palette.surfaceElevated.opacity(0.90))
                    )
                    .frame(width: min(boxW - 24, 340))
                    .position(x: boxX + boxW / 2, y: boxY + boxH / 2)
                    .allowsHitTesting(false)
                    .transition(.opacity)
                    .zIndex(2)
                }

                if showMappingHighlight {
                    let highlightShape = RoundedRectangle(cornerRadius: 12, style: .continuous)

                    ZStack(alignment: .topLeading) {
                        highlightShape
                            .strokeBorder(palette.energyMid, lineWidth: 2.5)
                            .fill(palette.energyMid.opacity(palette.isDark ? 0.12 : 0.08))
                            .frame(width: boxW, height: boxH)
                            .offset(x: boxX, y: boxY)

                        if !coordinator.mappingHighlightLabel.isEmpty {
                            Text(coordinator.mappingHighlightLabel)
                                .font(.caption.weight(.semibold).monospacedDigit())
                                .foregroundStyle(palette.inkPrimary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .tactorSurface(.elevated, cornerRadius: 12)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(palette.energyMid, lineWidth: 1)
                                )
                                .offset(
                                    x: min(max(boxX + 12, 12), max(maxW - 260, 12)),
                                    y: min(max(boxY + 12, 12), max(maxH - 48, 12))
                                )
                        }
                    }
                    .frame(width: maxW, height: maxH, alignment: .topLeading)
                    .allowsHitTesting(false)
                    .transition(.opacity)
                    .zIndex(3)
                }

                if let rawCenter = pencil.radialMenuCenter {
                    let clampedCenter = CGPoint(
                        x: min(max(rawCenter.x, 110), max(maxW - 110, 110)),
                        y: min(max(rawCenter.y, 110), max(maxH - 110, 110))
                    )

                    Color.black.opacity(0.001)
                        .frame(width: maxW, height: maxH)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            pencil.radialMenuCenter = nil
                        }
                        .zIndex(4)

                    StudioRadialDialHUD(
                        includeUndo: radialIncludeUndo,
                        onSelect: { tool in
                            switch tool {
                            case .brush:
                                coordinator.selectTool("brush")
                                showRadialSent("Sent B (Brush)")
                            case .eyedropper:
                                coordinator.selectTool("eyedropper")
                                showRadialSent("Sent I (Eyedropper)")
                            case .eraser:
                                coordinator.selectTool("eraser")
                                showRadialSent("Sent E (Eraser)")
                            case .undo:
                                sendUndo()
                                showRadialSent("Sent ⌘Z (Undo)")
                            }
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            pencil.radialMenuCenter = nil
                        },
                        onClose: {
                            pencil.radialMenuCenter = nil
                        }
                    )
                    .position(x: clampedCenter.x, y: clampedCenter.y)
                    .zIndex(5)
                }

                if keyboardMode == .software {
                    keyboardPausedVeil
                        .frame(width: maxW, height: maxH)
                        .zIndex(4)
                } else if coordinator.presentationState.statusKind == .accessibilityDenied
                            || coordinator.presentationState.statusKind == .permissionTimeout {
                    permissionBlockingOverlay(state: coordinator.presentationState)
                        .frame(width: maxW, height: maxH)
                        .zIndex(4)
                } else if isAnchoredInspectorOpen {
                    VStack {
                        HStack(spacing: 10) {
                            Image(systemName: allowCanvasTestingWhileInspectorOpen ? "hand.draw" : "pause.circle")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(palette.energyMid)
                            Text(allowCanvasTestingWhileInspectorOpen ? "Testing on canvas" : "Canvas paused while editing settings")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(palette.inkPrimary)
                            Button(allowCanvasTestingWhileInspectorOpen ? "Pause" : "Test on Canvas") {
                                allowCanvasTestingWhileInspectorOpen.toggle()
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(palette.energyBadgeInk)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .tactorSurface(.elevated, cornerRadius: 14)
                        .padding(.top, 14)
                        Spacer()
                    }
                    .frame(maxWidth: .infinity)
                    .zIndex(3)
                }

                // Floating contextual status & transfer cues (top corners, never shift canvas origin)
                VStack {
                    HStack(alignment: .top, spacing: 12) {
                        let status = coordinator.presentationState.statusKind
                        if status != .ready
                            && status != .keyboardPaused
                            && status != .accessibilityDenied
                            && status != .permissionTimeout {
                            recoveryBanner(state: coordinator.presentationState)
                        } else if !hasCompletedFirstTask && status == .ready && !isAnchoredInspectorOpen {
                            firstTaskOnboardingPill
                        }

                        Spacer(minLength: 8)

                        transferCueView
                    }
                    .padding(14)
                    Spacer(minLength: 0)
                }
                .frame(width: maxW, height: maxH)
                .zIndex(4)
            }
            .frame(width: maxW, height: maxH)
        }
    }

    private var firstTaskOnboardingPill: some View {
        HStack(spacing: 10) {
            Text("Move cursor with a finger, or draw with Apple Pencil")
                .font(.caption.weight(.medium))
                .foregroundStyle(palette.inkPrimary)
            Button("Skip") {
                hasCompletedFirstTask = true
                hasSeenWorkspaceGuide = true
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(palette.energyBadgeInk)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .tactorSurface(.elevated, cornerRadius: 14)
    }

    // MARK: - Contextual Recovery & Transfer Cues

    private func permissionBlockingOverlay(state: SessionPresentationState) -> some View {
        let isDenied = state.statusKind == .accessibilityDenied
        return ZStack {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(
                    reduceTransparency
                        ? palette.surfaceElevated.opacity(0.96)
                        : palette.canvasChassis.opacity(palette.isDark ? 0.68 : 0.76)
                )

            VStack(spacing: 14) {
                Image(systemName: isDenied ? "hand.raised.slash.fill" : "clock.badge.exclamationmark")
                    .font(.system(size: 32, weight: .semibold))
                    .foregroundStyle(palette.statusWarning)

                Text(isDenied ? "Input paused — Allow Tactor on \(state.deviceDisplayName)" : state.headline)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(palette.inkPrimary)
                    .multilineTextAlignment(.center)

                Text(state.detail)
                    .font(.subheadline)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                VStack(spacing: 8) {
                    if let primaryTitle = state.primaryAction.title {
                        Button {
                            performRecoveryAction(state.primaryAction)
                        } label: {
                            Text(primaryTitle)
                                .font(.body.weight(.semibold))
                                .foregroundStyle(palette.inkOnAccent)
                                .frame(maxWidth: .infinity, minHeight: 46)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(palette.energyMid)
                                )
                        }
                        .buttonStyle(.plain)
                    }

                    if let secondaryTitle = state.secondaryAction.title {
                        Button {
                            performRecoveryAction(state.secondaryAction)
                        } label: {
                            Text(secondaryTitle)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(palette.inkSecondary)
                                .frame(maxWidth: .infinity, minHeight: 40)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(maxWidth: 280)
                .padding(.top, 4)
            }
            .padding(26)
            .frame(maxWidth: 440)
            .tactorSurface(.elevated, cornerRadius: 20)
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(palette.statusWarning.opacity(0.65), lineWidth: 1)
                    .allowsHitTesting(false)
            )
            .padding(24)
        }
        .contentShape(Rectangle())
    }

    private func recoveryBanner(state: SessionPresentationState) -> some View {
        let isWarning = state.statusKind != .connecting && state.statusKind != .checkingPermissions
        return HStack(spacing: 10) {
            if state.statusKind == .reconnecting && !coordinator.isReconnectTimedOut {
                ProgressView()
                    .tint(palette.energyMid)
            } else {
                statusIndicatorGlyph(for: state.statusKind)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(state.headline)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.inkPrimary)
                Text(state.detail)
                    .font(.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(2)
            }

            if let primaryTitle = state.primaryAction.title {
                Button {
                    performRecoveryAction(state.primaryAction)
                } label: {
                    Text(primaryTitle)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.inkOnAccent)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 34)
                        .background(Capsule().fill(palette.energyMid))
                }
                .buttonStyle(.plain)
            }

            if let secondaryTitle = state.secondaryAction.title {
                Button {
                    performRecoveryAction(state.secondaryAction)
                } label: {
                    Text(secondaryTitle)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(palette.inkPrimary)
                        .padding(.horizontal, 10)
                        .frame(minHeight: 34)
                        .background(
                            Capsule()
                                .fill(palette.surfaceRaised)
                                .overlay(Capsule().strokeBorder(palette.boundary, lineWidth: 1))
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: 580, alignment: .leading)
        .tactorSurface(.elevated, cornerRadius: 16)
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(
                    isWarning ? palette.statusWarning.opacity(0.65) : palette.boundaryStrong,
                    lineWidth: 1
                )
                .allowsHitTesting(false)
        )
    }

    @ViewBuilder
    private var transferCueView: some View {
        if let name = coordinator.uploadName,
           let progress = coordinator.uploadProgress,
           progress < 1.0 {
            HStack(spacing: 8) {
                Image(systemName: "arrow.up.doc.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.energyBadgeInk)
                Text(name)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Text("\(Int(progress * 100))%")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(palette.energyBadgeInk)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 38)
            .tactorSurface(.elevated, cornerRadius: 16)
        } else if let error = coordinator.fileTransferError {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.circle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.statusDanger)
                Text(error)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(2)
                Button {
                    coordinator.clearFileTransferError()
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(palette.inkSecondary)
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Dismiss file transfer error")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .tactorSurface(.elevated, cornerRadius: 16)
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(palette.statusDanger.opacity(0.55), lineWidth: 1)
                    .allowsHitTesting(false)
            )
        }
    }

    // MARK: - Software Keyboard Paused Veil & Slim Accessory

    private var keyboardPausedVeil: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(
                    reduceTransparency
                        ? palette.surfaceElevated.opacity(0.96)
                        : palette.canvasChassis.opacity(palette.isDark ? 0.62 : 0.72)
                )

            VStack(spacing: 12) {
                Image(systemName: "keyboard")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(palette.energyMid)

                Text("Keyboard mode — Touch & Pencil paused")
                    .font(.headline)
                    .foregroundStyle(palette.inkPrimary)

                Text("On-screen modifiers remain active. Hide the keyboard to resume drawing and cursor movement.")
                    .font(.subheadline)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)

                Button {
                    keyboardMode = .off
                } label: {
                    Text("Hide Keyboard & Resume")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.inkOnAccent)
                        .padding(.horizontal, 18)
                        .frame(minHeight: 44)
                        .background(Capsule().fill(palette.energyMid))
                }
                .buttonStyle(.plain)
            }
            .padding(24)
            .tactorSurface(.elevated, cornerRadius: 18)
            .padding(.bottom, dockedKeyboardHeight > 0 ? dockedKeyboardHeight + 56 : 0)
        }
        .contentShape(Rectangle())
    }

    private var keyboardAccessory: some View {
        VStack(spacing: 8) {
            if showAccessoryFunctionKeys {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(FunctionKey.allCases) { key in
                            HardwareKeycapButton(cornerRadius: 10) {
                                coordinator.sendFunctionKey(key)
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            } label: {
                                Text(key.title)
                                    .font(.caption.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(palette.inkPrimary)
                                    .frame(minWidth: 44, minHeight: 38)
                            }
                        }
                    }
                }
            }

            HStack(spacing: 8) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(StudioModifier.allCases) { modifier in
                            StudioCompactModifierPill(
                                modifier: modifier,
                                isRemoteInputAllowed: coordinator.connectionState == .active && coordinator.isHostAccessibilityTrusted
                            )
                        }
                    }
                }

                Button {
                    withAnimation(TactorMotion.resolve(TactorMotion.press, reduceMotion: reduceMotion)) {
                        showAccessoryFunctionKeys.toggle()
                    }
                } label: {
                    Label("Function keys", systemImage: showAccessoryFunctionKeys ? "chevron.down" : "chevron.up")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(showAccessoryFunctionKeys ? palette.inkOnAccent : palette.inkPrimary)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 38)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(showAccessoryFunctionKeys ? palette.energyMid : palette.surfaceRaised)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .strokeBorder(showAccessoryFunctionKeys ? Color.clear : palette.boundary, lineWidth: 1)
                                )
                        )
                }
                .buttonStyle(.plain)

                Button {
                    keyboardMode = .off
                } label: {
                    Text("Done")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.inkOnAccent)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 38)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(palette.energyMid)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .tactorSurface(.elevated, cornerRadius: 16)
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(palette.boundaryStrong, lineWidth: 1)
                .allowsHitTesting(false)
        )
        .onDisappear {
            releaseHeldModifiersOnly()
        }
    }

    // MARK: - Toast & Drop Overlays

    @ViewBuilder
    private var toastLayer: some View {
        let message = radialFeedbackMessage ?? coordinator.profileDeltaMessage ?? pencil.lastEventMessage
        if let message {
            VStack {
                Spacer()
                HStack(spacing: 8) {
                    HardwareLED(color: palette.energyMid, isLit: true, size: 6)
                    Text(message)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.inkPrimary)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .tactorSurface(.elevated, cornerRadius: 18)
                .padding(.bottom, 22)
                .transition(.opacity)
            }
            .allowsHitTesting(false)
            .zIndex(7)
        }
    }

    private func showRadialSent(_ text: String) {
        radialFeedbackMessage = text
        radialFeedbackClearTask?.cancel()
        radialFeedbackClearTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.6))
            guard !Task.isCancelled else { return }
            radialFeedbackMessage = nil
        }
    }

    @ViewBuilder
    private var dropLayer: some View {
        if isDropTargeted {
            ZStack {
                Label("Drop file to send to Mac", systemImage: "doc.badge.arrow.up")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 11)
                    .tactorSurface(.elevated, cornerRadius: 20)
            }
            .padding(24)
            .allowsHitTesting(false)
            .zIndex(8)
        }
    }

    // MARK: - Helpers & Actions

    @ViewBuilder
    private func statusIndicatorGlyph(for kind: SessionStatusKind) -> some View {
        switch kind {
        case .ready:
            Circle()
                .fill(palette.statusSuccess)
                .frame(width: 8, height: 8)
        case .keyboardPaused:
            Image(systemName: "keyboard")
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.energyMid)
        case .connecting, .reconnecting, .checkingPermissions:
            Image(systemName: "arrow.triangle.2.circlepath")
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.energyMid)
        case .accessibilityDenied, .permissionTimeout, .hostBusy, .pairingRequired, .unsupportedVersion:
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.statusWarning)
        case .unpaired, .unreachable:
            Image(systemName: "wifi.slash")
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.statusDanger)
        }
    }

    private var transportTag: String {
        coordinator.presentationState.activeRouteLabel
    }

    private func openSettings(at category: SettingsCategory?, opener: HeaderFocusTarget) {
        lastOpenerControl = opener
        settingsDeepLink = category
        showSettings = true
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private func closeSettingsAndRestoreFocus() {
        showExpressKeysEditor = false
        showSettings = false
        allowCanvasTestingWhileInspectorOpen = false
        restoreFocus(to: lastOpenerControl)
    }

    private func restoreFocus(to target: HeaderFocusTarget) {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(80))
            headerFocus = target
        }
    }

    private func performRecoveryAction(_ action: SessionRecoveryAction) {
        switch action {
        case .none:
            break
        case .scanPairingCode:
            onScanPairingCode()
        case .openConnectionOptions:
            onOpenConnectionOptions()
        case .showAccessibilitySteps:
            onShowAccessibilitySteps()
        case .retryConnection:
            coordinator.retryConnection()
        case .checkPermissionsAgain:
            coordinator.recheckHostPermissions()
        }
    }

    private func announceStatusTransitionIfNeeded(_ state: SessionPresentationState) {
        let key = "\(state.statusKind)|\(state.headline)"
        guard key != lastAnnouncedStatusKey else { return }
        lastAnnouncedStatusKey = key
        UIAccessibility.post(notification: .announcement, argument: state.accessibilitySummary)
    }

    private func releaseHeldModifiersOnly() {
        ModifierState.shared.clear()
        publishModifierState()
    }

    private func releaseAllInputState() {
        ModifierState.shared.clear()
        SafetyGestureState.shared.clear()
        publishModifierState()
        UDPClient.shared.sendImmediateResetHeartbeat()
    }

    private func handleRingStep(_ steps: Int) {
        guard coordinator.canAcceptRemoteInput else { return }
        let count = min(abs(steps), 4)
        let forward = steps > 0
        switch ringMode {
        case .brushSize:
            let keyCode = forward ? VPadKeycode.rightBracket : VPadKeycode.leftBracket
            for _ in 0..<count {
                coordinator.sendShortcut(keyCode: keyCode, modifiers: ModifierState.shared.snapshot())
            }
        case .canvasZoom:
            let keyCode: UInt16 = forward ? 24 : 27
            let mods = ModifierState.shared.snapshot() | ModifierMask.command.rawValue
            for _ in 0..<count {
                coordinator.sendShortcut(keyCode: keyCode, modifiers: mods)
            }
        case .scroll:
            let dy: Float32 = forward ? 28 : -28
            for _ in 0..<count {
                UDPClient.shared.send(VPadPacket.trackpadScroll(
                    dx: 0,
                    dy: dy,
                    modifiers: ModifierState.shared.snapshot()
                ))
            }
        }
    }

    private func sendUndo() {
        coordinator.sendShortcut(keyCode: VPadKeycode.z, modifiers: ModifierMask.command.rawValue)
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first else { return false }
        provider.loadFileRepresentation(forTypeIdentifier: UTType.data.identifier) { url, _ in
            guard let url else { return }
            let destination = FileManager.default.temporaryDirectory
                .appendingPathComponent(url.lastPathComponent)
            try? FileManager.default.removeItem(at: destination)
            do {
                try FileManager.default.copyItem(at: url, to: destination)
                Task { @MainActor in
                    coordinator.upload(destination)
                }
            } catch {
                NSLog("VPad drop copy failed: \(error.localizedDescription)")
            }
        }
        return true
    }

    private func copyAndUpload(_ url: URL) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed { url.stopAccessingSecurityScopedResource() }
        }
        let destination = FileManager.default.temporaryDirectory
            .appendingPathComponent(url.lastPathComponent)
        try? FileManager.default.removeItem(at: destination)
        do {
            try FileManager.default.copyItem(at: url, to: destination)
            coordinator.upload(destination)
        } catch {
            NSLog("VPad file copy failed: \(error.localizedDescription)")
        }
    }

    #if DEBUG
    private func applyDebugPresentationHooks() {
        let env = ProcessInfo.processInfo.environment
        if env["VPAD_SHOW_RADIAL"] == "1" {
            pencil.radialMenuCenter = CGPoint(x: 480, y: 360)
        }
        if env["VPAD_SHOW_CONNECTION"] == "1" {
            settingsDeepLink = .connection
            showSettings = true
        } else if env["VPAD_SHOW_TOUCHPAD_SETTINGS"] == "1" {
            settingsDeepLink = .touchpad
            showSettings = true
        } else if env["VPAD_SHOW_PENCIL_SETTINGS"] == "1" {
            settingsDeepLink = .pencil
            showSettings = true
        } else if env["VPAD_SHOW_FUNCTION_KEYS_SETTINGS"] == "1" {
            settingsDeepLink = .shortcutsProfiles
            showSettings = true
        } else if env["VPAD_SHOW_ABOUT_SETTINGS"] == "1" {
            settingsDeepLink = .general
            showSettings = true
        } else if env["VPAD_SHOW_SETTINGS"] == "1" {
            settingsDeepLink = nil
            showSettings = true
        }
        if env["VPAD_SHOW_AREA_MAPPING"] == "1" {
            showAreaMappingEditor = true
        }
        if env["VPAD_SHOW_PRESSURE_CURVE"] == "1" {
            showPressureCurveEditor = true
        }
        if env["VPAD_SHOW_FUNCTION_PAD"] == "1" {
            showFunctionPad = true
        }
        if env["VPAD_SHOW_KEYBOARD"] == "1" {
            keyboardMode = .software
        }
        if let raw = env["VPAD_FAKE_KEYBOARD_HEIGHT"], let value = Double(raw) {
            dockedKeyboardHeight = CGFloat(value)
        }
    }
    #endif
}

// MARK: - Connection Details Popover

private struct ConnectionDetailsPopover: View {
    @ObservedObject var coordinator: SessionCoordinator
    let onOpenConnectionSettings: () -> Void
    let onScanPairingCode: () -> Void
    let onShowAccessibilitySteps: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @State private var showDiagnostics = false

    private var palette: TactorPalette {
        TactorPalette.resolved(for: colorScheme, contrast: colorSchemeContrast)
    }

    private var stabilitySummary: String {
        if coordinator.recentDisconnectCount == 0 {
            return coordinator.isConnected ? "No recent disconnects" : "Not connected yet"
        }
        if let last = coordinator.lastDisconnectDate {
            let formatted = last.formatted(.relative(presentation: .named))
            return "Interrupted \(coordinator.recentDisconnectCount)× · Last \(formatted)"
        }
        return "Interrupted \(coordinator.recentDisconnectCount)× this session"
    }

    var body: some View {
        let state = coordinator.presentationState

        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(state.headline)
                        .font(.headline)
                        .foregroundStyle(palette.inkPrimary)
                    Spacer()
                    Text(state.connectionBadge)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(palette.energyBadgeInk)
                }
                Text(state.detail)
                    .font(.subheadline)
                    .foregroundStyle(palette.inkSecondary)
                Text(stabilitySummary)
                    .font(.caption)
                    .foregroundStyle(palette.inkMuted)
            }

            HardwareDivider()

            VStack(spacing: 8) {
                detailRow(
                    "Active Route",
                    value: coordinator.isConnected ? coordinator.activeTransportRoute.displayName : "Not connected"
                )
                detailRow("Preferred Mode", value: coordinator.transportMode.title)
            }

            DisclosureGroup("Live Diagnostics", isExpanded: $showDiagnostics) {
                VStack(spacing: 8) {
                    detailRow("Address", value: coordinator.remoteHost ?? "No data", monospaced: true)
                    detailRow(
                        "UDP RTT",
                        value: coordinator.udpLatencyMilliseconds.map { String(format: "%.1f ms", $0) } ?? "No data",
                        monospaced: true
                    )
                    detailRow(
                        "TCP RTT",
                        value: coordinator.latencyMilliseconds.map { String(format: "%.1f ms", $0) } ?? "No data",
                        monospaced: true
                    )
                    detailRow("Dropped (this session)", value: "\(coordinator.droppedPackets)", monospaced: true)
                    Text("RTT is round-trip network ping; not pen-to-display latency.")
                        .font(.caption2)
                        .foregroundStyle(palette.inkMuted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.top, 8)
            }
            .font(.subheadline.weight(.medium))
            .tint(palette.energyMid)

            if let diag = coordinator.lastConnectionDiagnostic, state.statusKind != .ready {
                Text(diag)
                    .font(.caption.monospaced())
                    .foregroundStyle(palette.inkSecondary)
            }

            HardwareDivider()

            HStack(spacing: 8) {
                if state.statusKind == .accessibilityDenied {
                    Button("Show steps") {
                        onShowAccessibilitySteps()
                    }
                    .buttonStyle(HardwareKeycapStyle(isActive: true, cornerRadius: 10))
                } else if state.statusKind == .pairingRequired {
                    Button("Scan pairing code") {
                        onScanPairingCode()
                    }
                    .buttonStyle(HardwareKeycapStyle(isActive: true, cornerRadius: 10))
                }

                Button {
                    onOpenConnectionSettings()
                } label: {
                    Text("Connection Settings")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 40)
                }
                .buttonStyle(HardwareKeycapStyle(cornerRadius: 10))
            }
        }
        .padding(16)
        .background(palette.surfaceElevated)
    }

    private func detailRow(_ label: String, value: String, monospaced: Bool = false) -> some View {
        HStack {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(palette.inkSecondary)
            Spacer()
            Text(value)
                .font(monospaced ? .subheadline.monospacedDigit() : .subheadline.weight(.medium))
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)
        }
    }
}

// MARK: - Window-Coordinate Keyboard Metrics Observer

private struct KeyboardMetricsObserver: UIViewRepresentable {
    let onDockedHeightChange: (CGFloat) -> Void
    let onSystemKeyboardHidden: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(
            onDockedHeightChange: onDockedHeightChange,
            onSystemKeyboardHidden: onSystemKeyboardHidden
        )
    }

    func makeUIView(context: Context) -> ObserverView {
        let view = ObserverView()
        context.coordinator.attach(to: view)
        return view
    }

    func updateUIView(_ uiView: ObserverView, context: Context) {
        context.coordinator.onDockedHeightChange = onDockedHeightChange
        context.coordinator.onSystemKeyboardHidden = onSystemKeyboardHidden
    }

    static func dismantleUIView(_ uiView: ObserverView, coordinator: Coordinator) {
        coordinator.detach()
    }

    final class ObserverView: UIView {
        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            backgroundColor = .clear
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }
    }

    @MainActor
    final class Coordinator {
        var onDockedHeightChange: (CGFloat) -> Void
        var onSystemKeyboardHidden: () -> Void
        private weak var view: UIView?
        private var observers: [NSObjectProtocol] = []

        init(
            onDockedHeightChange: @escaping (CGFloat) -> Void,
            onSystemKeyboardHidden: @escaping () -> Void
        ) {
            self.onDockedHeightChange = onDockedHeightChange
            self.onSystemKeyboardHidden = onSystemKeyboardHidden
        }

        func attach(to view: UIView) {
            self.view = view
            guard observers.isEmpty else { return }

            let willChange = NotificationCenter.default.addObserver(
                forName: UIResponder.keyboardWillChangeFrameNotification,
                object: nil,
                queue: .main
            ) { [weak self] note in
                let endFrame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect
                Task { @MainActor [weak self] in
                    self?.handleKeyboardFrame(endFrame)
                }
            }

            let willHide = NotificationCenter.default.addObserver(
                forName: UIResponder.keyboardWillHideNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.onDockedHeightChange(0)
                    self?.onSystemKeyboardHidden()
                }
            }

            observers = [willChange, willHide]
        }

        private func handleKeyboardFrame(_ screenFrame: CGRect?) {
            guard let screenFrame,
                  let window = view?.window else {
                onDockedHeightChange(0)
                return
            }
            let localFrame = window.convert(screenFrame, from: nil)
            let intersection = window.bounds.intersection(localFrame)
            guard !intersection.isNull, intersection.height > 1 else {
                onDockedHeightChange(0)
                return
            }
            // Floating keyboards have narrower width than the docked keyboard; keep accessory at bottom margin.
            let isDocked = intersection.width >= window.bounds.width * 0.75
                && intersection.maxY >= window.bounds.height - 8
            onDockedHeightChange(isDocked ? intersection.height : 0)
        }

        func detach() {
            for token in observers {
                NotificationCenter.default.removeObserver(token)
            }
            observers.removeAll()
        }
    }
}

// MARK: - Canvas Bridge

private struct HardwareCanvasRepresentable: UIViewRepresentable {
    let pencil: PencilProManager
    let palette: TactorPalette
    let reduceMotion: Bool
    let activeNormalizedRect: CGRect
    let isRemoteInputBlocked: Bool
    let onActiveContactsChanged: (Bool) -> Void
    let onAuthoritativeAspectRatioChanged: (Double) -> Void
    let onPencilDrawingChanged: (Bool) -> Void
    let onFirstUserInput: () -> Void
    let onCalibrateArea: () -> Void

    func makeUIView(context: Context) -> HybridCanvasView {
        let canvas = HybridCanvasView(frame: .zero)
        canvas.onPacket = { packet in
            UDPClient.shared.send(packet)
        }
        canvas.onActiveContactsChanged = onActiveContactsChanged
        canvas.onAuthoritativeAspectRatioChanged = onAuthoritativeAspectRatioChanged
        canvas.onPencilDrawingChanged = onPencilDrawingChanged
        canvas.onFirstUserInput = onFirstUserInput
        canvas.onCalibrateArea = onCalibrateArea
        canvas.applyTheme(palette: palette, reduceMotion: reduceMotion)
        canvas.activeNormalizedRect = activeNormalizedRect
        canvas.isRemoteInputBlocked = isRemoteInputBlocked
        pencil.attach(to: canvas)
        return canvas
    }

    func updateUIView(_ uiView: HybridCanvasView, context: Context) {
        uiView.onActiveContactsChanged = onActiveContactsChanged
        uiView.onAuthoritativeAspectRatioChanged = onAuthoritativeAspectRatioChanged
        uiView.onPencilDrawingChanged = onPencilDrawingChanged
        uiView.onFirstUserInput = onFirstUserInput
        uiView.onCalibrateArea = onCalibrateArea
        uiView.applyTheme(palette: palette, reduceMotion: reduceMotion)
        uiView.activeNormalizedRect = activeNormalizedRect
        uiView.isRemoteInputBlocked = isRemoteInputBlocked
    }
}

// MARK: - Tactile ExpressKeys Pill

private struct StudioExpressKeyPill: View {
    let slot: ExpressKeySlot
    @ObservedObject var coordinator: SessionCoordinator
    @State private var pressed = false

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let palette = TactorPalette.resolved(for: colorScheme, contrast: contrast)
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)

        Group {
            switch slot.kind {
            case .modifier(let rawMask):
                let mask = ModifierMask(rawValue: rawMask)
                VStack(spacing: 2) {
                    if let symbol = slot.symbol, !symbol.isEmpty {
                        Image(systemName: symbol)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(pressed ? palette.tactileBadgeInk : palette.inkSecondary)
                    }
                    Text(slot.label)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    if pressed {
                        Text("Held")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(palette.tactileBadgeInk)
                    }
                }
                .padding(.horizontal, 4)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(
                    shape
                        .fill(pressed ? palette.tactileMid.opacity(palette.isDark ? 0.22 : 0.14) : palette.surfaceRaised)
                        .overlay(
                            shape.strokeBorder(pressed ? palette.tactileMid : palette.boundary, lineWidth: pressed ? 1.5 : 1)
                        )
                )
                .scaleEffect((pressed && !reduceMotion) ? 0.97 : 1.0)
                .animation(TactorMotion.resolve(TactorMotion.press, reduceMotion: reduceMotion), value: pressed)
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { _ in setModifierPressed(true, mask: mask) }
                        .onEnded { _ in setModifierPressed(false, mask: mask) }
                )
                .onDisappear {
                    if pressed {
                        setModifierPressed(false, mask: mask)
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: ModifierState.clearedNotification)) { _ in
                    if pressed {
                        pressed = false
                    }
                }
                .accessibilityAddTraits(.isButton)
                .accessibilityValue(pressed ? "Pressed" : "Released")

            case .action(let action):
                HardwareKeycapButton(cornerRadius: 10) {
                    guard coordinator.canAcceptRemoteInput else { return }
                    coordinator.executeAction(action)
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                } label: {
                    VStack(spacing: 2) {
                        if let symbol = slot.symbol, !symbol.isEmpty {
                            Image(systemName: symbol)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(palette.inkSecondary)
                        }
                        Text(slot.label)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .padding(.horizontal, 4)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(shape)
                }
            }
        }
        .accessibilityLabel(slot.label)
    }

    private func setModifierPressed(_ value: Bool, mask: ModifierMask) {
        guard value != pressed else { return }
        if value && !coordinator.canAcceptRemoteInput {
            return
        }
        pressed = value
        ModifierState.shared.set(mask, enabled: value)
        publishModifierState()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
}

private enum StudioModifier: String, CaseIterable, Identifiable {
    case command
    case shift
    case option
    case control
    case space

    var id: String { rawValue }

    var legend: String {
        switch self {
        case .command: return "Cmd"
        case .shift: return "Shift"
        case .option: return "Opt"
        case .control: return "Ctrl"
        case .space: return "Space"
        }
    }

    var symbol: String? {
        switch self {
        case .command: return "command"
        case .shift: return "shift"
        case .option: return "option"
        case .control: return "control"
        case .space: return nil
        }
    }

    var mask: ModifierMask {
        switch self {
        case .command: return .command
        case .shift: return .shift
        case .option: return .option
        case .control: return .control
        case .space: return .space
        }
    }
}

private struct StudioCompactModifierPill: View {
    let modifier: StudioModifier
    var isRemoteInputAllowed: Bool = true
    @State private var pressed = false

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let palette = TactorPalette.resolved(for: colorScheme, contrast: contrast)
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)

        Group {
            if let symbol = modifier.symbol {
                Image(systemName: symbol)
                    .font(.subheadline.weight(.semibold))
            } else {
                Text("Space")
                    .font(.caption.weight(.semibold))
            }
        }
        .foregroundStyle(pressed ? palette.tactileBadgeInk : palette.inkPrimary)
        .padding(.horizontal, 12)
        .frame(minWidth: 44, minHeight: 38)
        .background(
            shape
                .fill(pressed ? palette.tactileMid.opacity(palette.isDark ? 0.22 : 0.14) : palette.surfaceRaised)
                .overlay(
                    shape.strokeBorder(pressed ? palette.tactileMid : palette.boundary, lineWidth: pressed ? 1.5 : 1)
                )
        )
        .scaleEffect((pressed && !reduceMotion) ? 0.97 : 1.0)
        .animation(TactorMotion.resolve(TactorMotion.press, reduceMotion: reduceMotion), value: pressed)
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in setPressed(true) }
                .onEnded { _ in setPressed(false) }
        )
        .onDisappear {
            if pressed {
                setPressed(false)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: ModifierState.clearedNotification)) { _ in
            if pressed {
                pressed = false
            }
        }
        .accessibilityLabel(modifier.legend)
        .accessibilityValue(pressed ? "Pressed" : "Released")
    }

    private func setPressed(_ value: Bool) {
        guard value != pressed else { return }
        if value && !isRemoteInputAllowed {
            return
        }
        pressed = value
        ModifierState.shared.set(modifier.mask, enabled: value)
        publishModifierState()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
}

@MainActor
private func publishModifierState() {
    UDPClient.shared.send(VPadPacket.trackpadMove(
        dx: 0,
        dy: 0,
        modifiers: ModifierState.shared.snapshot()
    ))
}

// MARK: - Pencil Pro Radial HUD

private enum StudioRadialTool: String, Identifiable {
    case brush
    case eyedropper
    case eraser
    case undo

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .brush: return "paintbrush.pointed"
        case .eyedropper: return "eyedropper"
        case .eraser: return "eraser"
        case .undo: return "arrow.uturn.backward"
        }
    }

    var label: String {
        switch self {
        case .brush: return "Brush"
        case .eyedropper: return "Picker"
        case .eraser: return "Eraser"
        case .undo: return "Undo"
        }
    }

    static func activeTools(includeUndo: Bool) -> [StudioRadialTool] {
        includeUndo ? [.brush, .undo, .eraser] : [.brush, .eyedropper, .eraser]
    }
}

private struct StudioRadialDialHUD: View {
    let includeUndo: Bool
    let onSelect: (StudioRadialTool) -> Void
    let onClose: () -> Void
    @State private var candidateTool: StudioRadialTool?

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let palette = TactorPalette.resolved(for: colorScheme, contrast: contrast)
        let tools = StudioRadialTool.activeTools(includeUndo: includeUndo)

        ZStack {
            Circle()
                .fill(Color.clear)
                .frame(width: 184, height: 184)
                .tactorChromeShell(in: Circle())
                .contentShape(Circle())
                .shadow(
                    color: Color.black.opacity(palette.isDark ? 0.42 : 0.14),
                    radius: 16,
                    y: 4
                )

            ForEach(Array(tools.enumerated()), id: \.element) { index, tool in
                let isCandidate = candidateTool == tool
                Button {
                    onSelect(tool)
                } label: {
                    VStack(spacing: 2) {
                        Image(systemName: tool.symbol)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(isCandidate ? palette.inkOnAccent : palette.inkPrimary)
                        Text(tool.label)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(isCandidate ? palette.inkOnAccent : palette.inkSecondary)
                    }
                    .frame(width: 56, height: 56)
                    .background(
                        Circle()
                            .fill(isCandidate ? palette.energyMid : palette.surfaceRaised)
                            .overlay(
                                Circle()
                                    .strokeBorder(isCandidate ? Color.clear : palette.boundary, lineWidth: 1)
                            )
                    )
                    .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .offset(radialOffset(for: index))
            }

            Button(action: onClose) {
                VStack(spacing: 1) {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(palette.inkSecondary)
                }
                .frame(width: 38, height: 38)
                .background(
                    Circle()
                        .fill(palette.surfaceRaised)
                        .overlay(
                            Circle()
                                .strokeBorder(palette.boundaryStrong, lineWidth: 1)
                        )
                )
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Cancel tool dial")
        }
        .frame(width: 192, height: 192)
        .contentShape(Circle())
        .simultaneousGesture(
            DragGesture(minimumDistance: 6, coordinateSpace: .local)
                .onChanged { value in
                    candidateTool = hitTool(at: value.location, tools: tools)
                }
                .onEnded { value in
                    let picked = hitTool(at: value.location, tools: tools)
                    candidateTool = nil
                    if let picked {
                        onSelect(picked)
                    } else {
                        onClose()
                    }
                }
        )
        .transition(reduceMotion ? .opacity : .scale(scale: 0.86).combined(with: .opacity))
    }

    private func hitTool(at point: CGPoint, tools: [StudioRadialTool]) -> StudioRadialTool? {
        let dx = point.x - 96
        let dy = point.y - 96
        let dist = hypot(dx, dy)
        guard dist >= 26 && dist <= 110 else { return nil }
        var bestTool: StudioRadialTool?
        var bestDist = Double.greatestFiniteMagnitude
        for (index, tool) in tools.enumerated() {
            let offset = radialOffset(for: index)
            let d = hypot(Double(dx - offset.width), Double(dy - offset.height))
            if d < bestDist {
                bestDist = d
                bestTool = tool
            }
        }
        return bestTool
    }

    private func radialAngle(for index: Int) -> Double {
        -Double.pi / 2 + Double(index) * (2 * Double.pi / 3)
    }

    private func radialOffset(for index: Int) -> CGSize {
        let angle = radialAngle(for: index)
        return CGSize(width: cos(angle) * 58, height: sin(angle) * 58)
    }
}
