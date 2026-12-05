import SwiftUI
import UIKit
import UniformTypeIdentifiers
import VPadProtocol

struct HardwareWorkspaceView: View {
    @StateObject private var coordinator = SessionCoordinator()
    @StateObject private var pencil = PencilProManager()
    @ObservedObject private var guidedAccess = GuidedAccessMonitor.shared
    @ObservedObject private var expressKeys = ExpressKeysStore.shared
    @Environment(\.scenePhase) private var scenePhase

    @AppStorage("vpad.ui.railOnRight") private var railOnRight = false
    @AppStorage("vpad.ui.railCollapsed") private var railCollapsed = false

    @State private var keyboardMode: KeyboardMode = .off
    @State private var keyboardHeight: CGFloat = 0
    @State private var showConsoleDrawer = false
    @State private var consoleSection: SettingsSection = .touchpad
    @State private var showExpressKeysEditor = false
    @State private var showFunctionPad = false
    @State private var showFileImporter = false
    @State private var isDropTargeted = false
    @State private var ringMode: TouchRingMode = .brushSize
    @State private var showMappingHighlight = false
    @State private var highlightDismissTask: Task<Void, Never>?

    var body: some View {
        ZStack {
            HardwarePalette.chassis.ignoresSafeArea()

            KeyboardHost(mode: $keyboardMode)
                .frame(width: 1, height: 1)
                .opacity(0.01)
                .allowsHitTesting(false)

            ScreenEdgeDeferringView(enabled: !guidedAccess.isEnabled)
                .frame(width: 1, height: 1)
                .allowsHitTesting(false)

            VStack(spacing: 10) {
                topFloatingBar

                if coordinator.isConnected && !coordinator.isHostAccessibilityTrusted {
                    statusWarningBanner(
                        message: "Mac 端未开启「辅助功能」权限，无法控制光标。请在 Mac 系统设置 → 隐私与安全性 → 辅助功能中勾选 VirtualTabletPad",
                        actionTitle: nil
                    ) {}
                } else if !coordinator.isConnected, let error = coordinator.lastError, !error.isEmpty {
                    statusWarningBanner(
                        message: error,
                        actionTitle: "Link Settings"
                    ) {
                        openDrawer(at: .connection)
                    }
                }

                if keyboardHeight > 0 {
                    keyboardModePanel
                    Spacer(minLength: 0)
                    keyboardAccessory
                } else {
                    mainStageArea
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 8)
            .padding(.bottom, keyboardHeight > 0 ? keyboardHeight + 8 : 10)

            toastLayer
            dropLayer
        }
        .preferredColorScheme(.dark)
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .animation(.spring(response: 0.30, dampingFraction: 0.88), value: showConsoleDrawer)
        .animation(.spring(response: 0.28, dampingFraction: 0.86), value: railOnRight)
        .animation(.spring(response: 0.28, dampingFraction: 0.86), value: railCollapsed)
        .animation(.spring(response: 0.32, dampingFraction: 0.84), value: pencil.radialMenuCenter != nil)
        .animation(.spring(response: 0.28, dampingFraction: 0.86), value: keyboardHeight)
        .animation(.spring(response: 0.35, dampingFraction: 0.86), value: coordinator.uploadProgress)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
            guard let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
            keyboardHeight = max(0, activeWindowHeight - frame.minY)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardHeight = 0
        }
        .onAppear {
            #if DEBUG
            let environment = ProcessInfo.processInfo.environment
            if environment["VPAD_OFFLINE_PREVIEW"] != "1" {
                coordinator.start()
            }
            if environment["VPAD_SHOW_RADIAL"] == "1" {
                pencil.radialMenuCenter = CGPoint(x: 480, y: 360)
            }
            if environment["VPAD_SHOW_CONNECTION"] == "1" {
                consoleSection = .connection
                showConsoleDrawer = true
            }
            if environment["VPAD_SHOW_TOUCHPAD_SETTINGS"] == "1" {
                consoleSection = .touchpad
                showConsoleDrawer = true
            }
            if environment["VPAD_SHOW_PENCIL_SETTINGS"] == "1" {
                consoleSection = .pencil
                showConsoleDrawer = true
            }
            if environment["VPAD_SHOW_FUNCTION_KEYS_SETTINGS"] == "1" {
                consoleSection = .functionKeys
                showConsoleDrawer = true
            }
            if environment["VPAD_SHOW_ABOUT_SETTINGS"] == "1" {
                consoleSection = .about
                showConsoleDrawer = true
            }
            if environment["VPAD_SHOW_FUNCTION_PAD"] == "1" {
                showFunctionPad = true
            }
            if environment["VPAD_SHOW_KEYBOARD"] == "1" {
                keyboardMode = .software
            }
            if let raw = environment["VPAD_FAKE_KEYBOARD_HEIGHT"],
               let value = Double(raw) {
                keyboardHeight = CGFloat(value)
            }
            #endif
        }
        .onDisappear {
            ModifierState.shared.clear()
            SafetyGestureState.shared.clear()
            publishModifierState()
            coordinator.stop()
            keyboardMode = .off
            pencil.radialMenuCenter = nil
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                pencil.cancelActiveCanvasInputs()
                ModifierState.shared.clear()
                SafetyGestureState.shared.clear()
                publishModifierState()
                UDPClient.shared.sendImmediateResetHeartbeat()
                keyboardMode = .off
                pencil.radialMenuCenter = nil
            }
        }
        .onChange(of: coordinator.activeProfile, initial: true) { _, profile in
            pencil.profileGestureBindingsOverride = (profile.bundleIdentifier == "*") ? nil : profile.pencilGestures
        }
        .onChange(of: coordinator.mappingHighlightTrigger) { _, _ in
            highlightDismissTask?.cancel()
            withAnimation(.easeOut(duration: 0.18)) {
                showMappingHighlight = true
            }
            highlightDismissTask = Task { @MainActor in
                try? await Task.sleep(for: .seconds(1.5))
                guard !Task.isCancelled else { return }
                withAnimation(.easeIn(duration: 0.28)) {
                    showMappingHighlight = false
                }
            }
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
    }

    // MARK: - Top Floating Capsule Bar (Full Liquid Glass)

    private func statusWarningBanner(
        message: String,
        actionTitle: String?,
        action: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(HardwarePalette.amber)
            Text(message)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.92))
                .lineLimit(2)
            Spacer(minLength: 6)
            if let actionTitle {
                Button(action: action) {
                    Text(actionTitle)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(HardwarePalette.amber))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .liquidGlass(in: Capsule(style: .continuous), tint: HardwarePalette.amber.opacity(0.24))
    }

    private var topFloatingBar: some View {
        LiquidGlassGroup(spacing: 10) {
            HStack(spacing: 10) {
                leadingStatusPod

                if let name = coordinator.uploadName, let progress = coordinator.uploadProgress, progress < 1.0 {
                    uploadProgressPill(name: name, progress: progress)
                }

                Spacer(minLength: 8)

                trailingUtilityPod
            }
            .frame(height: 42)
        }
    }

    private var leadingStatusPod: some View {
        HStack(spacing: 0) {
            Button {
                openDrawer(at: .connection)
            } label: {
                HStack(spacing: 8) {
                    Circle()
                        .fill(connectionLEDColor)
                        .frame(width: 7, height: 7)
                    Text(connectionTitle)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                    Text(transportTag)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.68))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.white.opacity(0.10)))
                    if let rtt = rttText {
                        Text(rtt)
                            .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                            .foregroundStyle(.white.opacity(0.62))
                    }
                }
                .padding(.horizontal, 12)
                .frame(height: 36)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Rectangle()
                .fill(HardwarePalette.hairline)
                .frame(width: 1, height: 18)

            Button {
                openDrawer(at: .profiles)
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "slider.horizontal.2.square")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(coordinator.activeProfile.bundleIdentifier == "*" ? .white.opacity(0.62) : HardwarePalette.amber)
                    Text(coordinator.activeProfile.name)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.92))
                        .lineLimit(1)
                }
                .padding(.horizontal, 12)
                .frame(height: 36)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .liquidGlass(in: Capsule(style: .continuous), interactive: true)
    }

    private var trailingUtilityPod: some View {
        HStack(spacing: 2) {
            topIconButton(symbol: "arrow.up.doc", label: "Send file") {
                showFileImporter = true
            }
            keyboardMenuButton
            topIconButton(symbol: "function", label: "Function keys") {
                showFunctionPad = true
            }
            topIconButton(
                symbol: "arrow.left.arrow.right",
                label: railOnRight ? "Move tool pod left" : "Move tool pod right",
                isActive: railOnRight
            ) {
                railOnRight.toggle()
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            }
            topIconButton(
                symbol: railOnRight ? "sidebar.right" : "sidebar.left",
                label: railCollapsed ? "Show ExpressKeys" : "Hide ExpressKeys",
                isActive: !railCollapsed
            ) {
                railCollapsed.toggle()
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            }
            StudioPencilIndicator {
                openDrawer(at: .pencil)
            }
            topIconButton(
                symbol: "slider.horizontal.3",
                label: "Inspector",
                isActive: showConsoleDrawer
            ) {
                if showConsoleDrawer {
                    showExpressKeysEditor = false
                }
                showConsoleDrawer.toggle()
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            }
        }
        .padding(.horizontal, 4)
        .frame(height: 36)
        .liquidGlass(in: Capsule(style: .continuous), interactive: true)
    }

    private func uploadProgressPill(name: String, progress: Double) -> some View {
        HStack(spacing: 7) {
            Image(systemName: "arrow.up.doc.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(HardwarePalette.cyan)
            Text(name)
                .font(.system(size: 11.5, weight: .medium))
                .lineLimit(1)
            Text("\(Int(progress * 100))%")
                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                .foregroundStyle(HardwarePalette.cyan)
        }
        .padding(.horizontal, 12)
        .frame(height: 36)
        .liquidGlass(in: Capsule(style: .continuous), tint: HardwarePalette.cyan.opacity(0.28))
    }

    private func topIconButton(
        symbol: String,
        label: String,
        isActive: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(isActive ? Color.black : .white.opacity(0.86))
                .frame(width: 32, height: 28)
                .background(
                    Capsule(style: .continuous)
                        .fill(isActive ? Color.white : Color.clear)
                )
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private var keyboardMenuButton: some View {
        Menu {
            ForEach(KeyboardMode.allCases) { item in
                Button {
                    keyboardMode = item
                } label: {
                    Label(item.title, systemImage: item == keyboardMode ? "checkmark" : "keyboard")
                }
            }
        } label: {
            Image(systemName: keyboardMode == .off ? "keyboard" : "keyboard.fill")
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(keyboardMode == .off ? .white.opacity(0.86) : Color.black)
                .frame(width: 32, height: 28)
                .background(
                    Capsule(style: .continuous)
                        .fill(keyboardMode == .off ? Color.clear : Color.white)
                )
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .accessibilityLabel("Keyboard mode")
    }

    // MARK: - Main Stage + Hideable Customizable ExpressKeys + Auto-Fill Canvas + Slide-Over Inspector

    private var mainStageArea: some View {
        GeometryReader { geo in
            let inspectorWidth = min(max(geo.size.width * 0.36, 340), 400)
            let inspectorAlignment: Alignment = railOnRight ? .leading : .trailing
            let inspectorEdge: Edge = railOnRight ? .leading : .trailing
            let pullTabAlignment: Alignment = railOnRight ? .trailing : .leading

            ZStack(alignment: inspectorAlignment) {
                HStack(spacing: 14) {
                    if !railCollapsed && !railOnRight {
                        floatingToolPod
                            .transition(.move(edge: .leading).combined(with: .opacity))
                    }

                    cleanDrawingCanvas

                    if !railCollapsed && railOnRight {
                        floatingToolPod
                            .transition(.move(edge: .trailing).combined(with: .opacity))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if railCollapsed {
                    ZStack(alignment: pullTabAlignment) {
                        Color.clear
                        Button {
                            railCollapsed = false
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        } label: {
                            Image(systemName: railOnRight ? "chevron.left" : "chevron.right")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(.white.opacity(0.85))
                                .frame(width: 24, height: 56)
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .liquidGlass(in: Capsule(style: .continuous), interactive: true)
                        .padding(railOnRight ? .trailing : .leading, 6)
                        .accessibilityLabel("Show ExpressKeys")
                    }
                    .allowsHitTesting(true)
                    .zIndex(2)
                }

                if showConsoleDrawer {
                    WorkspaceSettingsView(
                        coordinator: coordinator,
                        pencil: pencil,
                        keyboardMode: $keyboardMode,
                        selection: $consoleSection,
                        showExpressKeysEditor: $showExpressKeysEditor,
                        onClose: {
                            showExpressKeysEditor = false
                            showConsoleDrawer = false
                        }
                    )
                    .frame(width: inspectorWidth)
                    .frame(maxHeight: .infinity)
                    .liquidGlass(in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .stroke(Color.white.opacity(0.14), lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(0.55), radius: 24, x: railOnRight ? 8 : -8, y: 4)
                    .transition(.move(edge: inspectorEdge).combined(with: .opacity))
                    .zIndex(4)
                }
            }
        }
    }

    // MARK: - Hug-Content Liquid Glass ExpressKeys Tool Pod

    private var floatingToolPod: some View {
        LiquidGlassGroup(spacing: 8) {
            VStack(spacing: 10) {
                if expressKeys.showTouchRing {
                    HardwareTouchRing(mode: $ringMode, onStep: handleRingStep)
                    HardwareDivider()
                        .padding(.horizontal, 4)
                }

                if !expressKeys.slots.isEmpty {
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 6) {
                            ForEach(expressKeys.slots) { slot in
                                StudioExpressKeyPill(slot: slot, coordinator: coordinator)
                            }
                        }
                    }
                    .frame(maxHeight: 280)
                    .fixedSize(horizontal: false, vertical: true)
                }

                HardwareDivider()
                    .padding(.horizontal, 4)

                HStack(spacing: 6) {
                    Button {
                        consoleSection = .touchpad
                        showExpressKeysEditor = true
                        showConsoleDrawer = true
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    } label: {
                        Image(systemName: "slider.horizontal.2.square")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.88))
                            .frame(maxWidth: .infinity)
                            .frame(height: 30)
                            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .liquidGlass(in: RoundedRectangle(cornerRadius: 10, style: .continuous), interactive: true)
                    .accessibilityLabel("Customize ExpressKeys")

                    Button {
                        railCollapsed = true
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    } label: {
                        Image(systemName: railOnRight ? "chevron.right" : "chevron.left")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.76))
                            .frame(width: 30, height: 30)
                            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .liquidGlass(in: RoundedRectangle(cornerRadius: 10, style: .continuous), interactive: true)
                    .accessibilityLabel("Hide ExpressKeys")
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 12)
            .frame(width: 106)
            .liquidGlass(in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
        .shadow(color: .black.opacity(0.40), radius: 14, y: 6)
    }

    // MARK: - Auto-Fill Pure Liquid Glass Stage Canvas

    private var cleanDrawingCanvas: some View {
        GeometryReader { geo in
            let maxW = max(geo.size.width, 1)
            let maxH = max(geo.size.height, 1)

            ZStack(alignment: .topLeading) {
                HardwareCanvasRepresentable(
                    pencil: pencil,
                    isConnected: coordinator.isConnected,
                    activeNormalizedRect: coordinator.activeTabletNormalizedRect
                )
                .frame(width: maxW, height: maxH)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(
                            isDropTargeted
                                ? HardwarePalette.cyan
                                : Color.white.opacity(0.11),
                            lineWidth: isDropTargeted ? 2 : 1
                        )
                )

                if showMappingHighlight {
                    let norm = coordinator.activeTabletNormalizedRect
                    let boxW = max(norm.width * maxW, 12)
                    let boxH = max(norm.height * maxH, 12)
                    let boxX = norm.minX * maxW
                    let boxY = norm.minY * maxH

                    ZStack(alignment: .topLeading) {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(HardwarePalette.cyan, lineWidth: 2)
                            .shadow(color: HardwarePalette.cyan.opacity(0.65), radius: 8)
                            .frame(width: boxW, height: boxH)
                            .offset(x: boxX, y: boxY)

                        if !coordinator.mappingHighlightLabel.isEmpty {
                            Text(coordinator.mappingHighlightLabel)
                                .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .liquidGlass(in: Capsule(style: .continuous), tint: HardwarePalette.cyan.opacity(0.35))
                                .offset(x: boxX + 10, y: boxY + 10)
                        }
                    }
                    .frame(width: maxW, height: maxH, alignment: .topLeading)
                    .allowsHitTesting(false)
                    .transition(.opacity)
                    .zIndex(5)
                }

                if let center = pencil.radialMenuCenter {
                    StudioRadialDialHUD(
                        onSelect: { tool in
                            switch tool {
                            case .pen:
                                coordinator.selectTool("brush")
                            case .eraser:
                                coordinator.selectTool("eraser")
                            case .undo:
                                sendUndo()
                            }
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            pencil.radialMenuCenter = nil
                        },
                        onClose: {
                            pencil.radialMenuCenter = nil
                        }
                    )
                    .position(x: center.x, y: center.y)
                    .zIndex(6)
                }
            }
            .frame(width: maxW, height: maxH)
            .onChange(of: geo.size, initial: true) { _, nextSize in
                let ratio = Double(nextSize.width / max(nextSize.height, 1))
                Task { @MainActor in
                    coordinator.updateCanvasAspectRatio(ratio)
                }
            }
        }
    }

    // MARK: - Keyboard Mode Deck

    private var keyboardModePanel: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(HardwarePalette.cyan)
                .frame(width: 7, height: 7)
            Text("Keyboard Bridge Active")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
            Text("Drawing surface paused while typing")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.58))
            Spacer()
            Button {
                keyboardMode = .off
            } label: {
                Label("Hide Keyboard", systemImage: "chevron.down")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(Color.white))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .frame(height: 44)
        .liquidGlass(in: Capsule(style: .continuous), interactive: true)
    }

    private var keyboardAccessory: some View {
        LiquidGlassGroup(spacing: 6) {
            VStack(spacing: 6) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(FunctionKey.allCases) { key in
                            Button {
                                coordinator.sendFunctionKey(key)
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            } label: {
                                Text(key.title)
                                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                                    .foregroundStyle(.white.opacity(0.92))
                                    .frame(width: 44, height: 36)
                            }
                            .buttonStyle(.plain)
                            .liquidGlass(in: RoundedRectangle(cornerRadius: 10, style: .continuous), interactive: true)
                        }
                    }
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(StudioModifier.allCases) { modifier in
                            StudioCompactModifierPill(modifier: modifier)
                        }
                        HardwareDivider().frame(width: 1, height: 22)
                        accessoryIcon("sun.min", label: "Brightness down") { coordinator.sendSystemAction(.brightnessDown) }
                        accessoryIcon("sun.max", label: "Brightness up") { coordinator.sendSystemAction(.brightnessUp) }
                        accessoryIcon("rectangle.3.group", label: "Mission Control") { coordinator.sendSystemAction(.missionControl) }
                        accessoryIcon("rectangle.on.rectangle", label: "App Exposé") { coordinator.sendSystemAction(.appExpose) }
                        accessoryIcon("chevron.left.2", label: "Desktop left") { coordinator.sendSystemAction(.desktopLeft) }
                        accessoryIcon("chevron.right.2", label: "Desktop right") { coordinator.sendSystemAction(.desktopRight) }
                        accessoryIcon("square.grid.3x3", label: "Launchpad") { coordinator.sendSystemAction(.launchpad) }
                        accessoryIcon("playpause", label: "Play/Pause") { coordinator.sendSystemAction(.playPause) }
                        accessoryIcon("speaker.minus", label: "Volume down") { coordinator.sendSystemAction(.volumeDown) }
                        accessoryIcon("speaker.plus", label: "Volume up") { coordinator.sendSystemAction(.volumeUp) }
                        accessoryIcon("speaker.slash", label: "Mute") { coordinator.sendSystemAction(.mute) }
                    }
                }
            }
            .padding(10)
            .liquidGlass(in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }

    private func accessoryIcon(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button {
            action()
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.white.opacity(0.9))
                .frame(width: 38, height: 36)
        }
        .buttonStyle(.plain)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 10, style: .continuous), interactive: true)
        .accessibilityLabel(label)
    }

    // MARK: - Overlays

    @ViewBuilder
    private var toastLayer: some View {
        if let message = pencil.lastEventMessage {
            VStack {
                Spacer()
                Text(message)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .liquidGlass(in: Capsule(style: .continuous))
                    .shadow(color: .black.opacity(0.45), radius: 10, y: 4)
                    .padding(.bottom, 22)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
            .allowsHitTesting(false)
            .zIndex(7)
        }
    }

    @ViewBuilder
    private var dropLayer: some View {
        if isDropTargeted {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(HardwarePalette.cyan, lineWidth: 2)
                .background(RoundedRectangle(cornerRadius: 22).fill(HardwarePalette.cyan.opacity(0.06)))
                .overlay {
                    Label("Drop file to send to Mac", systemImage: "doc.badge.arrow.up")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 11)
                        .liquidGlass(in: Capsule(style: .continuous), tint: HardwarePalette.cyan.opacity(0.45))
                }
                .padding(24)
                .allowsHitTesting(false)
                .zIndex(8)
        }
    }

    // MARK: - Helpers & Actions

    private func openDrawer(at section: SettingsSection) {
        if showConsoleDrawer && consoleSection == section {
            showConsoleDrawer = false
        } else {
            consoleSection = section
            showConsoleDrawer = true
        }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private func handleRingStep(_ steps: Int) {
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

    private func sendRedo() {
        coordinator.sendShortcut(
            keyCode: VPadKeycode.z,
            modifiers: ModifierMask.command.rawValue | ModifierMask.shift.rawValue
        )
    }

    private var activeWindowHeight: CGFloat {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow }?
            .bounds.height ?? UIScreen.main.bounds.height
    }

    private var connectionLEDColor: Color {
        switch coordinator.connectionState {
        case .active: return HardwarePalette.green
        case .handshaking: return HardwarePalette.cyan
        case .connecting, .reconnecting: return HardwarePalette.amber
        case .disconnected: return HardwarePalette.danger
        }
    }

    private var connectionTitle: String {
        switch coordinator.connectionState {
        case .active:
            return coordinator.peerName ?? "Connected"
        case .handshaking:
            return "Authenticating"
        case .connecting:
            return "Searching"
        case .reconnecting:
            return "Reconnecting"
        case .disconnected:
            return "Offline"
        }
    }

    private var transportTag: String {
        switch coordinator.transportMode {
        case .automatic: return "Wi-Fi"
        case .usb: return "USB"
        case .direct: return "IP"
        }
    }

    private var rttText: String? {
        if let udp = coordinator.udpLatencyMilliseconds {
            return String(format: "%.1f ms", udp)
        }
        if let tcp = coordinator.latencyMilliseconds {
            return String(format: "%.1f ms", tcp)
        }
        return nil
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
}

// MARK: - Canvas Bridge

private struct HardwareCanvasRepresentable: UIViewRepresentable {
    let pencil: PencilProManager
    let isConnected: Bool
    let activeNormalizedRect: CGRect

    func makeUIView(context: Context) -> HybridCanvasView {
        let canvas = HybridCanvasView(frame: .zero)
        canvas.onPacket = { packet in
            UDPClient.shared.send(packet)
        }
        canvas.ambientColor = isConnected ? HardwarePalette.uiCyan : HardwarePalette.uiAmber
        canvas.activeNormalizedRect = activeNormalizedRect
        pencil.attach(to: canvas)
        return canvas
    }

    func updateUIView(_ uiView: HybridCanvasView, context: Context) {
        uiView.ambientColor = isConnected ? HardwarePalette.uiCyan : HardwarePalette.uiAmber
        uiView.activeNormalizedRect = activeNormalizedRect
    }
}

// MARK: - Dynamic Liquid Glass ExpressKeys Pill

private struct StudioExpressKeyPill: View {
    let slot: ExpressKeySlot
    @ObservedObject var coordinator: SessionCoordinator
    @State private var pressed = false

    var body: some View {
        Group {
            switch slot.kind {
            case .modifier(let rawMask):
                let mask = ModifierMask(rawValue: rawMask)
                HStack(spacing: 6) {
                    if let symbol = slot.symbol, !symbol.isEmpty {
                        Image(systemName: symbol)
                            .font(.system(size: 13, weight: .semibold))
                    }
                    Text(slot.label)
                        .font(.system(size: 11.5, weight: .semibold))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .foregroundStyle(pressed ? Color.black : .white.opacity(0.92))
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity)
                .frame(height: 32)
                .liquidGlass(
                    in: RoundedRectangle(cornerRadius: 11, style: .continuous),
                    tint: pressed ? Color.white.opacity(0.90) : nil,
                    interactive: true
                )
                .background(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(pressed ? Color.white : Color.clear)
                )
                .scaleEffect(pressed ? 0.96 : 1.0)
                .animation(.easeOut(duration: 0.08), value: pressed)
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { _ in setModifierPressed(true, mask: mask) }
                        .onEnded { _ in setModifierPressed(false, mask: mask) }
                )

            case .action(let action):
                Button {
                    coordinator.executeAction(action)
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                } label: {
                    HStack(spacing: 6) {
                        if let symbol = slot.symbol, !symbol.isEmpty {
                            Image(systemName: symbol)
                                .font(.system(size: 12.5, weight: .semibold))
                        }
                        Text(slot.label)
                            .font(.system(size: 11.5, weight: .semibold))
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(.white.opacity(0.92))
                    .padding(.horizontal, 10)
                    .frame(maxWidth: .infinity)
                    .frame(height: 32)
                    .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                }
                .buttonStyle(.plain)
                .liquidGlass(
                    in: RoundedRectangle(cornerRadius: 11, style: .continuous),
                    interactive: true
                )
            }
        }
        .accessibilityLabel(slot.label)
    }

    private func setModifierPressed(_ value: Bool, mask: ModifierMask) {
        guard value != pressed else { return }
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
    @State private var pressed = false

    var body: some View {
        Group {
            if let symbol = modifier.symbol {
                Image(systemName: symbol)
                    .font(.system(size: 12.5, weight: .semibold))
            } else {
                Text("Space")
                    .font(.system(size: 11.5, weight: .semibold))
            }
        }
        .foregroundStyle(pressed ? Color.black : .white.opacity(0.92))
        .padding(.horizontal, 12)
        .frame(height: 36)
        .liquidGlass(
            in: RoundedRectangle(cornerRadius: 10, style: .continuous),
            tint: pressed ? Color.white.opacity(0.90) : nil,
            interactive: true
        )
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(pressed ? Color.white : Color.clear)
        )
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in setPressed(true) }
                .onEnded { _ in setPressed(false) }
        )
    }

    private func setPressed(_ value: Bool) {
        guard value != pressed else { return }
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

// MARK: - Pencil Activity Pill

private struct StudioPencilIndicator: View {
    let action: () -> Void
    @ObservedObject private var monitor = PencilStatusMonitor.shared

    var body: some View {
        Button(action: action) {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                let active = Date().timeIntervalSince(monitor.lastActivity) < 300
                HStack(spacing: 4) {
                    Circle()
                        .fill(active ? HardwarePalette.amber : Color.white.opacity(0.24))
                        .frame(width: 5, height: 5)
                    Image(systemName: "applepencil.tip")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(active ? .white : .white.opacity(0.58))
                }
                .padding(.horizontal, 8)
                .frame(height: 28)
                .contentShape(Capsule())
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Pencil settings")
    }
}

// MARK: - Creator Studio Radial HUD

private enum StudioRadialTool: String, CaseIterable, Identifiable {
    case pen
    case eraser
    case undo

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .pen: return "pencil.tip"
        case .eraser: return "eraser"
        case .undo: return "arrow.uturn.backward"
        }
    }

    var label: String {
        switch self {
        case .pen: return "Pen"
        case .eraser: return "Erase"
        case .undo: return "Undo"
        }
    }
}

private struct StudioRadialDialHUD: View {
    let onSelect: (StudioRadialTool) -> Void
    let onClose: () -> Void
    @State private var selected: StudioRadialTool = .pen

    var body: some View {
        LiquidGlassGroup(spacing: 16) {
            ZStack {
                Circle()
                    .fill(Color.clear)
                    .frame(width: 176, height: 176)
                    .liquidGlass(in: Circle())
                    .shadow(color: .black.opacity(0.45), radius: 18, y: 6)

                ForEach(Array(StudioRadialTool.allCases.enumerated()), id: \.element) { index, tool in
                    let isSelected = selected == tool
                    Button {
                        selected = tool
                        onSelect(tool)
                    } label: {
                        VStack(spacing: 2) {
                            Image(systemName: tool.symbol)
                                .font(.system(size: 15, weight: .semibold))
                            Text(tool.label)
                                .font(.system(size: 9.5, weight: .semibold))
                        }
                        .foregroundStyle(isSelected ? Color.black : .white.opacity(0.94))
                        .frame(width: 50, height: 50)
                        .background(
                            Circle()
                                .fill(isSelected ? Color.white : Color.clear)
                        )
                        .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .liquidGlass(
                        in: Circle(),
                        tint: isSelected ? Color.white.opacity(0.90) : nil,
                        interactive: true
                    )
                    .offset(radialOffset(for: index))
                }

                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white.opacity(0.8))
                        .frame(width: 28, height: 28)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .liquidGlass(in: Circle(), interactive: true)
                .accessibilityLabel("Close tool dial")
            }
            .frame(width: 184, height: 184)
        }
        .transition(.scale(scale: 0.72).combined(with: .opacity))
    }

    private func radialOffset(for index: Int) -> CGSize {
        let angle = -Double.pi / 2 + Double(index) * (2 * Double.pi / 3)
        return CGSize(width: cos(angle) * 54, height: sin(angle) * 54)
    }
}
