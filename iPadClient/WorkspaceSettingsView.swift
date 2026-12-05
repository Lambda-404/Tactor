import SwiftUI
import VPadProtocol

enum SettingsSection: String, CaseIterable, Identifiable, Hashable {
    case touchpad
    case pencil
    case profiles
    case functionKeys
    case connection
    case about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .touchpad: return "Touchpad"
        case .pencil: return "Pencil"
        case .profiles: return "Profiles"
        case .functionKeys: return "Fn Keys"
        case .connection: return "Link"
        case .about: return "Spec"
        }
    }

    var symbol: String {
        switch self {
        case .touchpad: return "hand.point.up.left"
        case .pencil: return "pencil.tip"
        case .profiles: return "slider.horizontal.2.square"
        case .functionKeys: return "function"
        case .connection: return "antenna.radiowaves.left.and.right"
        case .about: return "cpu"
        }
    }
}

struct WorkspaceSettingsView: View {
    @ObservedObject var coordinator: SessionCoordinator
    @ObservedObject var pencil: PencilProManager
    @ObservedObject private var pencilInputStore = PencilSettingsStore.shared
    @ObservedObject private var pairingStore = PairingProfileStore.shared
    @ObservedObject private var guidedAccess = GuidedAccessMonitor.shared
    @ObservedObject private var gestureEngine = GestureEngine.shared
    @Binding var keyboardMode: KeyboardMode
    @Binding var selection: SettingsSection
    @Binding var showExpressKeysEditor: Bool
    let onClose: () -> Void

    @ObservedObject private var expressKeys = ExpressKeysStore.shared
    @AppStorage("vpad.ui.railCollapsed") private var railCollapsed = false
    @AppStorage("vpad.ui.railOnRight") private var railOnRight = false

    @State private var showFunctionPad = false
    @State private var mode: TransportMode
    @State private var host: String
    @State private var showQRScanner = false
    @State private var scanError: String?
    @State private var profileEditRequest: ProfileEditRequest?
    @State private var pencilActionTarget: PencilActionTarget?
    @State private var gesturePatternRequest: GesturePatternRequest?
    @State private var draftPortion: MappingRegion?
    @State private var dragStartPortion: MappingRegion?

    private struct ProfileEditRequest: Identifiable, Hashable {
        let id = UUID()
        let profile: Profile
        let isNew: Bool

        static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
        func hash(into hasher: inout Hasher) { hasher.combine(id) }
    }

    private enum PencilActionTarget: String, Identifiable, Hashable {
        case squeeze
        case doubleTap
        var id: String { rawValue }
    }

    private struct GesturePatternRequest: Identifiable, Hashable {
        let id = UUID()
        let pattern: GesturePattern
        let isNew: Bool

        static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
        func hash(into hasher: inout Hasher) { hasher.combine(id) }
    }

    init(
        coordinator: SessionCoordinator,
        pencil: PencilProManager,
        keyboardMode: Binding<KeyboardMode>,
        selection: Binding<SettingsSection>,
        showExpressKeysEditor: Binding<Bool> = .constant(false),
        onClose: @escaping () -> Void
    ) {
        self.coordinator = coordinator
        self.pencil = pencil
        _keyboardMode = keyboardMode
        _selection = selection
        _showExpressKeysEditor = showExpressKeysEditor
        self.onClose = onClose
        _mode = State(initialValue: coordinator.transportMode)
        _host = State(initialValue: coordinator.manualHost)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.clear.ignoresSafeArea()
                VStack(spacing: 0) {
                    consoleHeader
                    sectionStrip
                    HardwareDivider()
                    detail
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $showExpressKeysEditor) {
                ExpressKeysEditorView(coordinator: coordinator)
            }
            .navigationDestination(item: $pencilActionTarget) { target in
                ActionEditorSheet(
                    title: target == .squeeze ? "Squeeze Binding" : "Double-tap Binding",
                    initialAction: target == .squeeze
                        ? pencil.gestureBindings.squeezeAction
                        : pencil.gestureBindings.doubleTapAction,
                    embeddedInNavigation: true,
                    onTest: { action in
                        coordinator.executeAction(action)
                    },
                    onSave: { updated in
                        if target == .squeeze {
                            pencil.gestureBindings.squeezeAction = updated
                        } else {
                            pencil.gestureBindings.doubleTapAction = updated
                        }
                    }
                )
            }
            .navigationDestination(item: $gesturePatternRequest) { request in
                GesturePatternEditorSheet(
                    pattern: request.pattern,
                    isNew: request.isNew,
                    embeddedInNavigation: true,
                    onSave: { updated in
                        gestureEngine.upsertPattern(updated)
                    },
                    onDelete: request.isNew ? nil : {
                        gestureEngine.removePattern(id: request.pattern.id)
                    }
                )
            }
            .navigationDestination(item: $profileEditRequest) { request in
                ProfileEditorView(
                    profile: request.profile,
                    isNew: request.isNew,
                    onTestAction: { action in
                        coordinator.executeAction(action)
                    },
                    onSave: { updated in
                        coordinator.saveProfile(updated)
                    },
                    onDelete: request.profile.bundleIdentifier == "*" ? nil : {
                        coordinator.deleteProfile(bundleIdentifier: request.profile.bundleIdentifier)
                    }
                )
            }
        }
        .preferredColorScheme(.dark)
        .onChange(of: coordinator.transportMode) { _, next in mode = next }
        .onChange(of: coordinator.manualHost) { _, next in
            if host.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { host = next }
        }
        .sheet(isPresented: $showFunctionPad) {
            FunctionPadView(coordinator: coordinator)
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showQRScanner) {
            QRScannerView { code in
                guard let profile = pairingStore.decode(code) else {
                    scanError = "That QR code is not a VirtualTabletPad pairing code."
                    return
                }
                scanError = nil
                pairingStore.save(profile)
                if profile.host == "usb" {
                    mode = .usb
                    host = ""
                    coordinator.applyConnection(mode: .usb, host: "")
                } else {
                    mode = .direct
                    host = profile.host
                    coordinator.applyConnection(mode: .direct, host: profile.host)
                }
            }
        }
    }

    // MARK: - Header & Single-Row Segmented Inspector Strip

    private var consoleHeader: some View {
        HStack(spacing: 10) {
            Text(selection.title)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(.white)
            Spacer()
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(.white.opacity(0.86))
                    .frame(width: 28, height: 28)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .liquidGlass(in: Circle(), interactive: true)
            .accessibilityLabel("Close inspector")
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    private var sectionStrip: some View {
        LiquidGlassGroup(spacing: 4) {
            HStack(spacing: 3) {
                ForEach(SettingsSection.allCases) { section in
                    let selected = selection == section
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            selection = section
                        }
                    } label: {
                        Image(systemName: section.symbol)
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(selected ? Color.black : .white.opacity(0.76))
                            .frame(maxWidth: .infinity)
                            .frame(height: 30)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(selected ? Color.white : Color.clear)
                            )
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(section.title)
                }
            }
            .padding(3)
            .liquidGlass(in: Capsule(style: .continuous), interactive: true)
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
        }
    }

    @ViewBuilder
    private var detail: some View {
        switch selection {
        case .touchpad:
            TouchpadSettingsView(embedded: true)
        case .pencil:
            pencilSettings
        case .profiles:
            profilesSettings
        case .functionKeys:
            functionSettings
        case .connection:
            connectionSettings
        case .about:
            aboutSettings
        }
    }

    // MARK: - Pencil Tab

    private var pencilSettings: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                areaMappingCard
                expressKeysShortcutCard
                gestureEngineCard
                stabilizationCard
                pencilProCard
                pressureCurveCard
                keyboardCard
                gesturesCard
            }
            .padding(16)
        }
    }

    private var areaMappingCard: some View {
        let mapping = coordinator.activeAreaMapping
        let activeNorm = coordinator.activeTabletNormalizedRect
        let activePct = Int((activeNorm.width * activeNorm.height * 100).rounded())
        let displayLabel = "\(Int(coordinator.hostDisplaySize.width))×\(Int(coordinator.hostDisplaySize.height))"
        let badge = coordinator.isConnected ? "\(displayLabel) · \(activePct)%" : "\(activePct)% Active"

        return HardwarePanelCard(title: "Tablet Area Mapping", badge: badge) {
            LiquidGlassGroup(spacing: 4) {
                HStack(spacing: 4) {
                    mappingModePill(
                        title: "Full Area",
                        subtitle: "Stretch",
                        selected: mapping.mappingMode == .fullArea
                    ) {
                        coordinator.updateActiveAreaMapping { $0.mappingMode = .fullArea }
                    }
                    mappingModePill(
                        title: "Force Proportions",
                        subtitle: "1:1 Circle",
                        selected: mapping.mappingMode == .forceProportions
                    ) {
                        coordinator.updateActiveAreaMapping { $0.mappingMode = .forceProportions }
                    }
                }
            }

            Text(
                mapping.mappingMode == .forceProportions
                    ? "Locks physical 1:1 geometry by cropping unused edges on the iPad canvas into dimmed dead zones."
                    : "Maps 100% of the touch canvas across the full target screen bounds."
            )
            .font(.system(size: 11.5))
            .foregroundStyle(.white.opacity(0.56))
            .fixedSize(horizontal: false, vertical: true)

            HardwareDivider()

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    HardwareKeycapButton(
                        isActive: mapping.screenScope == .mainDisplay,
                        cornerRadius: 8
                    ) {
                        coordinator.updateActiveAreaMapping {
                            $0.screenScope = .mainDisplay
                            $0.targetDisplayID = nil
                            $0.customRegion = nil
                        }
                    } label: {
                        Text("Main Display")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(mapping.screenScope == .mainDisplay ? Color.white : .white.opacity(0.84))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                    }

                    HardwareKeycapButton(
                        isActive: mapping.screenScope == .allDisplays,
                        cornerRadius: 8
                    ) {
                        coordinator.updateActiveAreaMapping {
                            $0.screenScope = .allDisplays
                            $0.targetDisplayID = nil
                            $0.customRegion = nil
                        }
                    } label: {
                        Text(coordinator.hostDisplayCount > 1 ? "All (\(coordinator.hostDisplayCount))" : "All Displays")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(mapping.screenScope == .allDisplays ? Color.white : .white.opacity(0.84))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                    }

                    ForEach(coordinator.availableDisplays) { display in
                        let isSelected = mapping.screenScope == .specificDisplay && mapping.targetDisplayID == display.displayID
                        HardwareKeycapButton(isActive: isSelected, cornerRadius: 8) {
                            coordinator.updateActiveAreaMapping {
                                $0.screenScope = .specificDisplay
                                $0.targetDisplayID = display.displayID
                                $0.customRegion = nil
                            }
                        } label: {
                            Text("\(display.name) (\(Int(display.frame.width))×\(Int(display.frame.height)))")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(isSelected ? Color.white : .white.opacity(0.84))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                        }
                    }
                }
            }

            HardwareDivider()

            interactiveTabletPortionMiniEditor(mapping: mapping)

            HStack(spacing: 6) {
                ForEach([
                    ("100%", Optional<MappingRegion>.none),
                    ("75%", MappingRegion.centered(scale: 0.75)),
                    ("BL 50%", MappingRegion(x: 0.0, y: 0.5, width: 0.5, height: 0.5)),
                    ("BR 50%", MappingRegion(x: 0.5, y: 0.5, width: 0.5, height: 0.5))
                ], id: \.0) { title, targetPortion in
                    let current = mapping.tabletPortion
                    let isSelected = (targetPortion == nil && current == nil) || (targetPortion == current)
                    HardwareKeycapButton(isActive: isSelected, cornerRadius: 8) {
                        coordinator.updateActiveAreaMapping { $0.tabletPortion = targetPortion }
                    } label: {
                        Text(title)
                            .font(.system(size: 11, weight: .semibold).monospacedDigit())
                            .foregroundStyle(isSelected ? Color.white : .white.opacity(0.84))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                }
            }

            HardwareDivider()

            HStack(spacing: 6) {
                ForEach([TabletRotation.rotation0, .rotation90, .rotation180, .rotation270], id: \.self) { rot in
                    let selected = mapping.rotation == rot
                    HardwareKeycapButton(isActive: selected, cornerRadius: 8) {
                        coordinator.updateActiveAreaMapping { $0.rotation = rot }
                    } label: {
                        Text("\(rot.rawValue)°")
                            .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                            .foregroundStyle(selected ? Color.white : .white.opacity(0.84))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                }
            }

            HardwareToggleRow(
                title: "Left-Handed Rotation",
                subtitle: "Flips coordinate mapping 180° for inverted grip.",
                isOn: Binding(
                    get: { mapping.isLeftHanded },
                    set: { next in coordinator.updateActiveAreaMapping { $0.isLeftHanded = next } }
                )
            )
        }
    }

    private func interactiveTabletPortionMiniEditor(mapping: AreaMappingConfiguration) -> some View {
        let portion = draftPortion ?? mapping.tabletPortion ?? MappingRegion(x: 0, y: 0, width: 1, height: 1)
        let aspect = max(CGFloat(coordinator.canvasAspectRatio), 0.5)

        return GeometryReader { geo in
            let frameW = min(geo.size.width, 130 * aspect)
            let frameH = frameW / aspect
            let originX = (geo.size.width - frameW) / 2.0
            let originY = (geo.size.height - frameH) / 2.0

            let effective = miniEffectiveRect(mapping: mapping, portion: portion)

            let pRect = CGRect(
                x: originX + CGFloat(portion.x) * frameW,
                y: originY + CGFloat(portion.y) * frameH,
                width: max(CGFloat(portion.width) * frameW, 12),
                height: max(CGFloat(portion.height) * frameH, 12)
            )
            let eRect = CGRect(
                x: originX + effective.minX * frameW,
                y: originY + effective.minY * frameH,
                width: max(effective.width * frameW, 8),
                height: max(effective.height * frameH, 8)
            )

            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.black.opacity(0.45))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(HardwarePalette.hairline, lineWidth: 1)
                    )
                    .frame(width: frameW, height: frameH)
                    .position(x: originX + frameW / 2.0, y: originY + frameH / 2.0)

                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(HardwarePalette.cyan.opacity(0.22))
                    .overlay(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .stroke(HardwarePalette.cyan, lineWidth: 1.5)
                    )
                    .frame(width: eRect.width, height: eRect.height)
                    .position(x: eRect.midX, y: eRect.midY)
                    .allowsHitTesting(false)

                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Color.clear)
                    .overlay(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .stroke(Color.white.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    )
                    .contentShape(Rectangle())
                    .frame(width: pRect.width, height: pRect.height)
                    .position(x: pRect.midX, y: pRect.midY)
                    .gesture(
                        DragGesture(minimumDistance: 1)
                            .onChanged { value in
                                if dragStartPortion == nil {
                                    dragStartPortion = mapping.tabletPortion ?? MappingRegion(x: 0, y: 0, width: 1, height: 1)
                                }
                                guard let start = dragStartPortion else { return }
                                let dx = Double(value.translation.width / max(frameW, 1))
                                let dy = Double(value.translation.height / max(frameH, 1))
                                let nx = min(max(start.x + dx, 0.0), 1.0 - start.width)
                                let ny = min(max(start.y + dy, 0.0), 1.0 - start.height)
                                draftPortion = MappingRegion(x: nx, y: ny, width: start.width, height: start.height)
                            }
                            .onEnded { _ in
                                commitMiniPortion()
                            }
                    )

                ForEach(0..<4, id: \.self) { idx in
                    let pt: CGPoint = {
                        switch idx {
                        case 0: return CGPoint(x: pRect.minX, y: pRect.minY)
                        case 1: return CGPoint(x: pRect.maxX, y: pRect.minY)
                        case 2: return CGPoint(x: pRect.minX, y: pRect.maxY)
                        default: return CGPoint(x: pRect.maxX, y: pRect.maxY)
                        }
                    }()
                    Circle()
                        .fill(Color.white)
                        .overlay(Circle().stroke(HardwarePalette.cyan, lineWidth: 2))
                        .frame(width: 14, height: 14)
                        .position(pt)
                        .gesture(
                            DragGesture(minimumDistance: 1)
                                .onChanged { value in
                                    if dragStartPortion == nil {
                                        dragStartPortion = mapping.tabletPortion ?? MappingRegion(x: 0, y: 0, width: 1, height: 1)
                                    }
                                    guard let start = dragStartPortion else { return }
                                    let dx = Double(value.translation.width / max(frameW, 1))
                                    let dy = Double(value.translation.height / max(frameH, 1))
                                    draftPortion = resizeMiniPortion(start: start, cornerIndex: idx, dx: dx, dy: dy)
                                }
                                .onEnded { _ in
                                    commitMiniPortion()
                                }
                        )
                }
            }
        }
        .frame(height: 132)
    }

    private func miniEffectiveRect(mapping: AreaMappingConfiguration, portion: MappingRegion) -> CGRect {
        var previewCfg = mapping
        previewCfg.tabletPortion = portion
        return previewCfg.activeTabletRect(for: CGRect(origin: .zero, size: coordinator.hostDisplaySize))
    }

    private func resizeMiniPortion(start: MappingRegion, cornerIndex: Int, dx: Double, dy: Double) -> MappingRegion {
        let minNorm = 0.20
        var minX = start.x
        var minY = start.y
        var maxX = start.x + start.width
        var maxY = start.y + start.height
        switch cornerIndex {
        case 0:
            minX = min(max(start.x + dx, 0.0), maxX - minNorm)
            minY = min(max(start.y + dy, 0.0), maxY - minNorm)
        case 1:
            maxX = max(min(start.x + start.width + dx, 1.0), minX + minNorm)
            minY = min(max(start.y + dy, 0.0), maxY - minNorm)
        case 2:
            minX = min(max(start.x + dx, 0.0), maxX - minNorm)
            maxY = max(min(start.y + start.height + dy, 1.0), minY + minNorm)
        default:
            maxX = max(min(start.x + start.width + dx, 1.0), minX + minNorm)
            maxY = max(min(start.y + start.height + dy, 1.0), minY + minNorm)
        }
        return MappingRegion(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    private func commitMiniPortion() {
        if let committed = draftPortion {
            let next: MappingRegion? = (committed.width >= 0.99 && committed.height >= 0.99) ? nil : committed
            coordinator.updateActiveAreaMapping { $0.tabletPortion = next }
        }
        draftPortion = nil
        dragStartPortion = nil
    }

    private func mappingModePill(
        title: String,
        subtitle: String,
        selected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                Text(subtitle)
                    .font(.system(size: 10))
                    .opacity(0.75)
            }
            .foregroundStyle(selected ? Color.black : .white.opacity(0.88))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(selected ? Color.white : Color.clear)
            )
        }
        .buttonStyle(.plain)
        .liquidGlass(
            in: RoundedRectangle(cornerRadius: 10, style: .continuous),
            tint: selected ? Color.white.opacity(0.9) : nil,
            interactive: true
        )
    }

    private var expressKeysShortcutCard: some View {
        HardwarePanelCard(
            title: "Side ExpressKeys",
            badge: railCollapsed ? "Hidden" : "\(expressKeys.slots.count) Keys"
        ) {
            HardwareToggleRow(
                title: "Show Side Keys",
                subtitle: "Hide to expand the touch canvas edge-to-edge.",
                isOn: Binding(
                    get: { !railCollapsed },
                    set: { railCollapsed = !$0 }
                )
            )
            HardwareDivider()
            Button {
                showExpressKeysEditor = true
            } label: {
                HardwareNavRow(
                    title: "Customize ExpressKeys",
                    valueText: "\(expressKeys.slots.count) Keys",
                    subtitle: "Add, reorder, bind modifiers or macros, toggle Jog Wheel."
                )
            }
            .buttonStyle(.plain)
        }
    }

    private var gestureEngineStatus: String {
        switch guidedAccess.preference {
        case .automatic:
            return "Auto · GA \(guidedAccess.isSystemGuidedAccessEnabled ? "On" : "Off")"
        case .native:
            return "Manual · Full"
        case .safe:
            return "Manual · Safe"
        }
    }

    private var gestureEngineCard: some View {
        HardwarePanelCard(title: "Gesture Engine", badge: gestureEngineStatus) {
            HStack(spacing: 6) {
                ForEach(GestureModePreference.allCases) { item in
                    let selected = guidedAccess.preference == item
                    HardwareKeycapButton(
                        isActive: selected,
                        accent: item == .safe ? HardwarePalette.amber : HardwarePalette.green,
                        cornerRadius: 8
                    ) {
                        guidedAccess.setPreference(item)
                    } label: {
                        HStack(spacing: 5) {
                            HardwareLED(
                                color: item == .safe ? HardwarePalette.amber : HardwarePalette.green,
                                isLit: selected,
                                size: 4.5
                            )
                            Text(item.title)
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                    }
                }
            }

            Text(guidedAccess.preference.detail)
                .font(.system(size: 11.5, design: .rounded))
                .foregroundStyle(.white.opacity(0.6))

            if guidedAccess.preference == .native,
               !guidedAccess.isSystemGuidedAccessEnabled {
                Text("iPadOS still owns 4/5-finger and edge swipes until real Guided Access is active.")
                    .font(.system(size: 11.5, design: .rounded))
                    .foregroundStyle(HardwarePalette.amber)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var stabilizationCard: some View {
        HardwarePanelCard(title: "Stabilization", badge: stabilizationLabel) {
            HardwareSliderRow(
                title: "Tremor Smoothing",
                valueText: stabilizationLabel,
                value: stabilizationBinding,
                range: 0...1,
                step: 0.05,
                minLabel: "Direct 0%",
                maxLabel: "Smooth 100%",
                subtitle: "0% tracks raw Pencil coordinates; higher values smooth hand jitter."
            )

            HStack(spacing: 6) {
                ForEach(PencilStabilizationPreset.allCases) { preset in
                    let selected = abs(pencilInputStore.settings.stabilization - preset.value) < 0.001
                    HardwareKeycapButton(isActive: selected, cornerRadius: 8) {
                        var next = pencilInputStore.settings
                        next.stabilization = preset.value
                        pencilInputStore.update(next)
                    } label: {
                        Text(preset.title)
                            .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(selected ? HardwarePalette.cyan : .white.opacity(0.78))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7)
                    }
                }
            }
        }
    }

    private var pencilProCard: some View {
        HardwarePanelCard(title: "Apple Pencil Pro") {
            Text("Squeeze Action")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.6))
            HStack(spacing: 6) {
                ForEach(SqueezeMode.allCases) { item in
                    let selected = pencil.squeezeMode == item
                    HardwareKeycapButton(isActive: selected, cornerRadius: 8) {
                        pencil.squeezeMode = item
                    } label: {
                        Text(item.title)
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(selected ? HardwarePalette.cyan : .white.opacity(0.8))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .padding(.horizontal, 4)
                    }
                }
            }

            if pencil.squeezeMode == .customAction {
                HardwareDivider()
                Button {
                    pencilActionTarget = .squeeze
                } label: {
                    HardwareNavRow(
                        title: "Squeeze Binding",
                        valueText: ActionDisplayFormatter.describe(pencil.gestureBindings.squeezeAction)
                    )
                }
                .buttonStyle(.plain)
            }

            HardwareDivider()

            Button {
                pencilActionTarget = .doubleTap
            } label: {
                HardwareNavRow(
                    title: "Double-tap Binding",
                    valueText: ActionDisplayFormatter.describe(pencil.gestureBindings.doubleTapAction)
                )
            }
            .buttonStyle(.plain)

            if let msg = pencil.lastEventMessage {
                HardwareDivider()
                HStack(spacing: 8) {
                    HardwareLED(color: HardwarePalette.cyan, isLit: true, size: 5)
                    Text(msg)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(HardwarePalette.cyan)
                }
            }
        }
    }

    private var pressureCurveCard: some View {
        HardwarePanelCard(
            title: "Pressure Curve",
            badge: pencilInputStore.profilePressureCurveOverride != nil ? "Profile Override" : nil
        ) {
            PressureCurveEditorView(config: Binding(
                get: { pencilInputStore.settings.pressureCurveConfig },
                set: { value in
                    var next = pencilInputStore.settings
                    next.pressureCurveConfig = value
                    pencilInputStore.update(next)
                }
            ))

            HardwareDivider()

            HardwareToggleRow(
                title: "Pen-only input (palm rejection)",
                subtitle: "Ignore capacitive finger touches while drawing with Pencil.",
                isOn: Binding(
                    get: { pencilInputStore.settings.penOnly },
                    set: { value in
                        var next = pencilInputStore.settings
                        next.penOnly = value
                        pencilInputStore.update(next)
                    }
                )
            )
        }
    }

    private var keyboardCard: some View {
        HardwarePanelCard(title: "Keyboard") {
            HStack(spacing: 6) {
                ForEach(KeyboardMode.allCases) { item in
                    let selected = keyboardMode == item
                    HardwareKeycapButton(isActive: selected, cornerRadius: 8) {
                        keyboardMode = item
                    } label: {
                        Text(item.title.replacingOccurrences(of: " Keyboard", with: ""))
                            .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(selected ? HardwarePalette.cyan : .white.opacity(0.8))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    }
                }
            }
        }
    }

    private var gesturesCard: some View {
        HardwarePanelCard(title: "Gestures") {
            ForEach(GestureEngine.bindings) { binding in
                VStack(alignment: .leading, spacing: 2) {
                    Text(binding.title)
                        .font(.system(size: 13, weight: .semibold))
                    Text(binding.detail)
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.55))
                }
                HardwareDivider()
            }

            HStack {
                Text("Custom Gesture Map")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.75))
                Spacer()
                HardwareKeycapButton(isActive: true, cornerRadius: 7) {
                    let usedIDs = Set(gestureEngine.patterns.map(\.id))
                    let nextID = (UInt16(1)...999).first { !usedIDs.contains($0) } ?? 1
                    gesturePatternRequest = GesturePatternRequest(
                        pattern: GesturePattern(id: nextID, tokens: [GestureToken.tap4.rawValue]),
                        isNew: true
                    )
                } label: {
                    Text("Add")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(HardwarePalette.cyan)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                }

                HardwareKeycapButton(cornerRadius: 7) {
                    gestureEngine.resetPatternsToDefaults()
                } label: {
                    Text("Reset")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.75))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                }
            }

            if gestureEngine.patterns.isEmpty {
                Text("No custom gesture patterns configured.")
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(.white.opacity(0.55))
            } else {
                ForEach(gestureEngine.patterns) { pattern in
                    HStack(spacing: 8) {
                        Button {
                            gesturePatternRequest = GesturePatternRequest(pattern: pattern, isNew: false)
                        } label: {
                            HStack(spacing: 8) {
                                Text("ID \(pattern.id)")
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    .foregroundStyle(HardwarePalette.cyan)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(RoundedRectangle(cornerRadius: 5).fill(Color.black.opacity(0.4)))
                                Text(pattern.tokens.joined(separator: " → "))
                                    .font(.system(size: 12.5, weight: .medium, design: .rounded))
                                    .foregroundStyle(.white.opacity(0.9))
                                Spacer()
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        HardwareKeycapButton(cornerRadius: 7) {
                            gestureEngine.triggerCustomGesture(id: pattern.id)
                        } label: {
                            Text("Test")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(HardwarePalette.green)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                        }
                    }
                    .padding(8)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.black.opacity(0.28))
                    )
                }
            }
        }
    }

    private var stabilizationBinding: Binding<Double> {
        Binding(
            get: { pencilInputStore.settings.stabilization },
            set: { value in
                var next = pencilInputStore.settings
                next.stabilization = value
                pencilInputStore.update(next)
            }
        )
    }

    private var stabilizationLabel: String {
        let percent = Int((pencilInputStore.settings.stabilization * 100).rounded())
        return "\(percent)%"
    }

    // MARK: - Profiles Tab

    private var profilesSettings: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HardwarePanelCard(
                    title: "Active Profile",
                    badge: coordinator.lockedProfileBundleID == nil ? "Auto-switch" : "Locked"
                ) {
                    HStack(spacing: 10) {
                        HardwareLED(
                            color: coordinator.lockedProfileBundleID == nil ? HardwarePalette.green : HardwarePalette.amber,
                            isLit: true
                        )
                        VStack(alignment: .leading, spacing: 2) {
                            Text(coordinator.activeProfile.name)
                                .font(.system(size: 16, weight: .bold, design: .rounded))
                            Text(coordinator.activeAppBundleID ?? "Waiting for Mac frontmost app…")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.55))
                        }
                        Spacer()
                    }

                    HardwareDivider()

                    HStack {
                        Text("Routing Mode")
                            .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                        Spacer()
                        Picker("Profile Mode", selection: Binding<String?>(
                            get: { coordinator.lockedProfileBundleID },
                            set: { coordinator.setLockedProfile($0) }
                        )) {
                            Text("Auto-switch by Mac app").tag(Optional<String>.none)
                            ForEach(coordinator.profileStore.profiles) { profile in
                                Text("Lock: \(profile.name)").tag(Optional(profile.bundleIdentifier))
                            }
                        }
                        .tint(HardwarePalette.cyan)
                    }
                }

                HardwarePanelCard(title: "Application Profiles", badge: "\(coordinator.profileStore.profiles.count)") {
                    HStack(spacing: 8) {
                        HardwareKeycapButton(isActive: true, cornerRadius: 9) {
                            let candidateBundle = coordinator.activeAppBundleID
                            let alreadyExists = candidateBundle.map { bid in
                                coordinator.profileStore.profiles.contains { $0.bundleIdentifier == bid }
                            } ?? false
                            let initialBundle = (alreadyExists ? nil : candidateBundle) ?? ""
                            let defaultName = initialBundle.split(separator: ".").last.map(String.init) ?? "New App"
                            profileEditRequest = ProfileEditRequest(
                                profile: Profile(bundleIdentifier: initialBundle, name: defaultName),
                                isNew: true
                            )
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "plus")
                                    .font(.system(size: 11, weight: .semibold))
                                Text("New Profile")
                                    .font(.system(size: 12, weight: .semibold))
                            }
                            .foregroundStyle(HardwarePalette.cyan)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                        }

                        HardwareKeycapButton(cornerRadius: 9) {
                            coordinator.resetProfiles()
                        } label: {
                            Text("Reset")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.white.opacity(0.78))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                        }
                    }

                    HardwareDivider()

                    ForEach(Array(coordinator.profileStore.profiles.enumerated()), id: \.element.id) { idx, profile in
                        let isActive = profile.bundleIdentifier == coordinator.activeProfile.bundleIdentifier
                        Button {
                            profileEditRequest = ProfileEditRequest(profile: profile, isNew: false)
                        } label: {
                            HStack(spacing: 10) {
                                HardwareLED(color: HardwarePalette.green, isLit: isActive, size: 5.5)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(profile.name)
                                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                                        .foregroundStyle(.white)
                                    Text(profile.bundleIdentifier)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(.white.opacity(0.5))
                                }
                                Spacer()
                                SilkscreenText(profile.pressureCurve.preset.title, color: HardwarePalette.cyan.opacity(0.85), size: 9)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 4)
                                    .background(RoundedRectangle(cornerRadius: 5).fill(Color.black.opacity(0.35)))
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(.white.opacity(0.35))
                            }
                            .padding(.vertical, 6)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if idx + 1 < coordinator.profileStore.profiles.count {
                            HardwareDivider()
                        }
                    }
                }
            }
            .padding(16)
        }
    }

    // MARK: - Function Keys Tab

    private var functionSettings: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                expressKeysShortcutCard
                FunctionKeysDeckView(coordinator: coordinator, compact: true)

                HardwareKeycapButton(isActive: true, cornerRadius: 10) {
                    showFunctionPad = true
                } label: {
                    HStack {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(HardwarePalette.cyan)
                        Text("Pop Out Full Function Deck")
                            .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                        Spacer()
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                }
            }
            .padding(16)
        }
    }

    // MARK: - Connection Tab

    private var connectionSettings: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HardwarePanelCard(
                    title: "Paired Mac",
                    badge: pairingStore.profile != nil ? "Trusted" : "Unpaired"
                ) {
                    HStack(spacing: 10) {
                        HardwareLED(
                            color: pairingStore.profile != nil ? HardwarePalette.green : HardwarePalette.amber,
                            isLit: true
                        )
                        VStack(alignment: .leading, spacing: 2) {
                            Text(pairingStore.profile?.name ?? "No paired Mac")
                                .font(.system(size: 14.5, weight: .semibold))
                            Text(
                                pairingStore.profile.map {
                                    $0.host == "usb" ? "USB Cable (usbmuxd)" : $0.host
                                } ?? "Scan the MacHost Pair iPad QR code."
                            )
                            .font(.system(size: 11.5).monospacedDigit())
                            .foregroundStyle(.white.opacity(0.58))
                        }
                        Spacer()
                        HardwareKeycapButton(isActive: true, cornerRadius: 8) {
                            showQRScanner = true
                        } label: {
                            Text("Scan QR")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 7)
                        }

                        if pairingStore.profile != nil {
                            HardwareKeycapButton(accent: HardwarePalette.danger, cornerRadius: 8) {
                                pairingStore.clear()
                            } label: {
                                Text("Forget")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(HardwarePalette.danger)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                            }
                        }
                    }

                    if let scanError {
                        Text(scanError)
                            .font(.system(size: 11.5, design: .rounded))
                            .foregroundStyle(HardwarePalette.amber)
                    }
                }

                HardwarePanelCard(title: "Transport") {
                    ForEach(TransportMode.allCases) { item in
                        let selected = mode == item
                        HardwareKeycapButton(isActive: selected, cornerRadius: 9) {
                            mode = item
                        } label: {
                            HStack(spacing: 10) {
                                HardwareLED(color: HardwarePalette.cyan, isLit: selected, size: 5)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title)
                                        .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                                        .foregroundStyle(.white)
                                    Text(item.detail)
                                        .font(.system(size: 11, design: .rounded))
                                        .foregroundStyle(.white.opacity(0.55))
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer()
                            }
                            .padding(10)
                        }
                    }

                    if mode == .direct {
                        HardwareDivider()
                        TextField("Mac IP (e.g. 192.168.1.100)", text: $host)
                            .font(.system(size: 14, design: .monospaced))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.numbersAndPunctuation)
                            .padding(11)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color.black.opacity(0.45))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .stroke(HardwarePalette.hairline, lineWidth: 1)
                                    )
                            )
                    }

                    HardwareKeycapButton(isActive: true, cornerRadius: 10) {
                        coordinator.applyConnection(mode: mode, host: host)
                    } label: {
                        HStack {
                            Spacer()
                            Text(coordinator.isConnected ? "Reconnect Link" : "Connect Link")
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                            Spacer()
                        }
                        .padding(.vertical, 11)
                    }
                    .disabled(mode == .direct && host.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                HardwarePanelCard(title: "Diagnostics", badge: statusText) {
                    telemetryRow("Status", value: statusText)
                    if let udpLatency = coordinator.udpLatencyMilliseconds {
                        HardwareDivider()
                        telemetryRow("UDP Ping", value: String(format: "%.1f ms", udpLatency))
                    }
                    if let latency = coordinator.latencyMilliseconds {
                        HardwareDivider()
                        telemetryRow(
                            coordinator.udpLatencyMilliseconds != nil ? "TCP Ping" : "Ping",
                            value: String(format: "%.1f ms", latency)
                        )
                    }
                    HardwareDivider()
                    telemetryRow("Dropped Packets", value: "\(coordinator.droppedPackets)")
                    if let error = coordinator.lastError {
                        HardwareDivider()
                        Text(error)
                            .font(.system(size: 11.5, design: .rounded))
                            .foregroundStyle(HardwarePalette.amber)
                    }
                }
            }
            .padding(16)
        }
    }

    private func telemetryRow(_ label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.75))
            Spacer()
            Text(value)
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white)
        }
    }

    private var statusText: String {
        switch coordinator.connectionState {
        case .active: return "Connected"
        case .handshaking: return "Authenticating…"
        case .connecting: return "Searching…"
        case .reconnecting: return "Reconnecting…"
        case .disconnected: return "Offline"
        }
    }

    // MARK: - About Tab

    private var aboutSettings: some View {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"

        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HardwarePanelCard(title: "About", badge: "v\(version) (\(build))") {
                    Text("VirtualTabletPad")
                        .font(.system(size: 19, weight: .bold))
                    HardwareDivider()
                    telemetryRow("Version", value: "\(version) (\(build))")
                    HardwareDivider()
                    telemetryRow("Protocol", value: "v2 · 28B VPadPacket")
                    HardwareDivider()
                    telemetryRow("Security", value: "Ed25519 + X25519 + AES-GCM")
                    HardwareDivider()
                    telemetryRow("Replay Guard", value: "128-packet sliding bitmap")
                    HardwareDivider()
                    Text("USB Cable runs over a raw usbmuxd TCP tunnel; Wi-Fi/AWDL uses encrypted 240 Hz UDP datagrams.")
                        .font(.system(size: 11.5, design: .rounded))
                        .foregroundStyle(.white.opacity(0.58))
                }
            }
            .padding(16)
        }
    }
}

// MARK: - Oscilloscope Pressure Curve Editor

struct PressureCurveEditorView: View {
    @Binding var config: PressureCurveConfiguration

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                ForEach(PressureCurveConfiguration.Preset.allCases) { preset in
                    let selected = config.preset == preset
                    HardwareKeycapButton(isActive: selected, cornerRadius: 8) {
                        config.selectPreset(preset)
                    } label: {
                        Text(preset.title)
                            .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(selected ? HardwarePalette.cyan : .white.opacity(0.78))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7)
                    }
                }
            }

            GeometryReader { geo in
                let size = min(geo.size.width, geo.size.height)
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.black.opacity(0.45))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(HardwarePalette.hairline, lineWidth: 1)
                        )

                    Path { path in
                        for frac in [0.25, 0.5, 0.75] {
                            let pos = size * frac
                            path.move(to: CGPoint(x: pos, y: 0))
                            path.addLine(to: CGPoint(x: pos, y: size))
                            path.move(to: CGPoint(x: 0, y: pos))
                            path.addLine(to: CGPoint(x: size, y: pos))
                        }
                    }
                    .stroke(Color.white.opacity(0.06), lineWidth: 1)

                    Path { path in
                        path.move(to: CGPoint(x: 0, y: size))
                        path.addLine(to: CGPoint(x: size, y: 0))
                    }
                    .stroke(Color.white.opacity(0.16), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))

                    Path { path in
                        path.move(to: CGPoint(x: 0, y: size))
                        for i in 1..<256 {
                            let x = (CGFloat(i) / 255.0) * size
                            let y = (1.0 - CGFloat(config.lookupTable[i])) * size
                            path.addLine(to: CGPoint(x: x, y: y))
                        }
                    }
                    .stroke(HardwarePalette.cyan, style: StrokeStyle(lineWidth: 2.2, lineCap: .round))

                    if config.preset == .custom {
                        let cp1 = CGPoint(x: config.controlPoint1.x * size, y: (1.0 - config.controlPoint1.y) * size)
                        let cp2 = CGPoint(x: config.controlPoint2.x * size, y: (1.0 - config.controlPoint2.y) * size)

                        Circle()
                            .fill(Color.white)
                            .overlay(Circle().stroke(HardwarePalette.cyan, lineWidth: 2))
                            .frame(width: 14, height: 14)
                            .position(cp1)
                            .gesture(
                                DragGesture()
                                    .onChanged { value in
                                        let nx = min(max(value.location.x / size, 0), 1)
                                        let ny = min(max(1.0 - value.location.y / size, 0), 1)
                                        config.updateControlPoints(p1: CGPoint(x: nx, y: ny), p2: config.controlPoint2)
                                    }
                            )

                        Circle()
                            .fill(Color.white)
                            .overlay(Circle().stroke(HardwarePalette.cyan, lineWidth: 2))
                            .frame(width: 14, height: 14)
                            .position(cp2)
                            .gesture(
                                DragGesture()
                                    .onChanged { value in
                                        let nx = min(max(value.location.x / size, 0), 1)
                                        let ny = min(max(1.0 - value.location.y / size, 0), 1)
                                        config.updateControlPoints(p1: config.controlPoint1, p2: CGPoint(x: nx, y: ny))
                                    }
                            )
                    }
                }
                .frame(width: size, height: size)
                .frame(maxWidth: .infinity)
            }
            .frame(height: 144)
        }
    }
}

// MARK: - Hardware Profile Editor (Pushed inside Console Drawer)

private struct ProfileEditorView: View {
    private enum ActionEditTarget: Identifiable, Hashable {
        case squeeze
        case doubleTap
        case functionKey(FunctionKey)

        var id: String {
            switch self {
            case .squeeze: return "squeeze"
            case .doubleTap: return "doubleTap"
            case .functionKey(let key): return "fn_\(key.rawValue)"
            }
        }
    }

    @State private var draft: Profile
    let isNew: Bool
    let onTestAction: (Action) -> Void
    let onSave: (Profile) -> Void
    let onDelete: (() -> Void)?
    @Environment(\.dismiss) private var dismiss
    @State private var selectedFunctionKey: FunctionKey = .f1
    @State private var actionEditTarget: ActionEditTarget?

    init(
        profile: Profile,
        isNew: Bool,
        onTestAction: @escaping (Action) -> Void,
        onSave: @escaping (Profile) -> Void,
        onDelete: (() -> Void)?
    ) {
        _draft = State(initialValue: profile)
        self.isNew = isNew
        self.onTestAction = onTestAction
        self.onSave = onSave
        self.onDelete = onDelete
    }

    private var trimmedBundleID: String {
        draft.bundleIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var trimmedName: String {
        draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canSave: Bool {
        !trimmedBundleID.isEmpty && !trimmedName.isEmpty
    }

    var body: some View {
        ZStack {
            HardwarePalette.chassis.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HardwarePanelCard(title: "Application") {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Profile Name")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.white.opacity(0.6))
                            TextField("Profile Name", text: $draft.name)
                                .font(.system(size: 14, weight: .medium))
                                .padding(10)
                                .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.35)))

                            Text("Bundle Identifier")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.white.opacity(0.6))
                            if draft.bundleIdentifier == "*" {
                                Text("* (Default fallback)")
                                    .font(.system(size: 13, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.65))
                                    .padding(10)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.28)))
                            } else {
                                TextField("com.adobe.Photoshop", text: $draft.bundleIdentifier)
                                    .font(.system(size: 13, design: .monospaced))
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                                    .padding(10)
                                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.4)))
                            }
                        }
                    }

                    HardwarePanelCard(title: "Pressure Curve") {
                        PressureCurveEditorView(config: $draft.pressureCurve)
                    }

                    HardwarePanelCard(title: "Pencil Pro") {
                        Button {
                            actionEditTarget = .squeeze
                        } label: {
                            HardwareNavRow(
                                title: "Squeeze",
                                valueText: ActionDisplayFormatter.describe(draft.pencilGestures.squeezeAction)
                            )
                        }
                        .buttonStyle(.plain)

                        HardwareDivider()

                        Button {
                            actionEditTarget = .doubleTap
                        } label: {
                            HardwareNavRow(
                                title: "Double-tap",
                                valueText: ActionDisplayFormatter.describe(draft.pencilGestures.doubleTapAction)
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    HardwarePanelCard(title: "Function Key Overrides") {
                        HStack {
                            Text("Target Key")
                                .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                            Spacer()
                            Picker("Function Key", selection: $selectedFunctionKey) {
                                ForEach(FunctionKey.allCases) { key in
                                    Text(key.title).tag(key)
                                }
                            }
                            .tint(HardwarePalette.cyan)
                        }

                        HardwareDivider()

                        let current = draft.functionKeyActions[selectedFunctionKey.rawValue]
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(selectedFunctionKey.title)
                                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                                Text(current.map(ActionDisplayFormatter.describe) ?? "Default macOS key")
                                    .font(.system(size: 11.5, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.6))
                            }
                            Spacer()
                            HardwareKeycapButton(isActive: true, cornerRadius: 8) {
                                actionEditTarget = .functionKey(selectedFunctionKey)
                            } label: {
                                Text("Edit")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(HardwarePalette.cyan)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                            }

                            if current != nil {
                                HardwareKeycapButton(accent: HardwarePalette.danger, cornerRadius: 8) {
                                    draft.functionKeyActions.removeValue(forKey: selectedFunctionKey.rawValue)
                                } label: {
                                    Text("Clear")
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundStyle(HardwarePalette.danger)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                }
                            }
                        }

                        if !draft.functionKeyActions.isEmpty {
                            HardwareDivider()
                            ForEach(draft.functionKeyActions.keys.sorted(), id: \.self) { keyNumber in
                                if let action = draft.functionKeyActions[keyNumber] {
                                    HStack {
                                        Text("F\(keyNumber)")
                                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                                            .foregroundStyle(HardwarePalette.amber)
                                        Spacer()
                                        Text(ActionDisplayFormatter.describe(action))
                                            .font(.system(size: 12, design: .monospaced))
                                            .foregroundStyle(.white.opacity(0.75))
                                    }
                                }
                            }
                        }
                    }

                    HardwarePanelCard(title: "Mac Area Mapping") {
                        HStack(spacing: 6) {
                            HardwareKeycapButton(
                                isActive: draft.areaMapping.mappingMode == .fullArea,
                                cornerRadius: 8
                            ) {
                                draft.areaMapping.mappingMode = .fullArea
                            } label: {
                                Text("Full Area")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(draft.areaMapping.mappingMode == .fullArea ? HardwarePalette.cyan : .white.opacity(0.84))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 7)
                            }
                            HardwareKeycapButton(
                                isActive: draft.areaMapping.mappingMode == .forceProportions,
                                cornerRadius: 8
                            ) {
                                draft.areaMapping.mappingMode = .forceProportions
                            } label: {
                                Text("Force 1:1")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(draft.areaMapping.mappingMode == .forceProportions ? HardwarePalette.cyan : .white.opacity(0.84))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 7)
                            }
                        }

                        HardwareDivider()

                        HStack(spacing: 6) {
                            Text("Target")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.white.opacity(0.65))
                            Spacer()
                            HardwareKeycapButton(
                                isActive: draft.areaMapping.screenScope == .mainDisplay,
                                cornerRadius: 8
                            ) {
                                draft.areaMapping.screenScope = .mainDisplay
                            } label: {
                                Text("Main")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(draft.areaMapping.screenScope == .mainDisplay ? HardwarePalette.cyan : .white.opacity(0.84))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                            }
                            HardwareKeycapButton(
                                isActive: draft.areaMapping.screenScope == .allDisplays,
                                cornerRadius: 8
                            ) {
                                draft.areaMapping.screenScope = .allDisplays
                            } label: {
                                Text("All Displays")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(draft.areaMapping.screenScope == .allDisplays ? HardwarePalette.cyan : .white.opacity(0.84))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                            }
                        }

                        HardwareDivider()
                        HardwareToggleRow(title: "Left-Handed Mode", isOn: $draft.areaMapping.isLeftHanded)
                        HardwareDivider()
                        Text("Rotation")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.6))
                        HStack(spacing: 6) {
                            ForEach([TabletRotation.rotation0, .rotation90, .rotation180, .rotation270], id: \.self) { rot in
                                let selected = draft.areaMapping.rotation == rot
                                HardwareKeycapButton(isActive: selected, cornerRadius: 8) {
                                    draft.areaMapping.rotation = rot
                                } label: {
                                    Text("\(rot.rawValue)°")
                                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(selected ? HardwarePalette.cyan : .white.opacity(0.8))
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 7)
                                }
                            }
                        }
                    }

                    if !isNew, let onDelete {
                        HardwareKeycapButton(accent: HardwarePalette.danger, cornerRadius: 10) {
                            onDelete()
                            dismiss()
                        } label: {
                            HStack {
                                Spacer()
                                Text("Delete Profile")
                                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                                    .foregroundStyle(HardwarePalette.danger)
                                Spacer()
                            }
                            .padding(.vertical, 12)
                        }
                    }
                }
                .padding(16)
            }
        }
        .navigationTitle(isNew ? "New Profile" : "Edit Profile")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    var normalized = draft
                    normalized.name = trimmedName
                    normalized.bundleIdentifier = trimmedBundleID
                    onSave(normalized)
                    dismiss()
                }
                .fontWeight(.semibold)
                .foregroundStyle(canSave ? HardwarePalette.cyan : .secondary)
                .disabled(!canSave)
            }
        }
        .preferredColorScheme(.dark)
        .navigationDestination(item: $actionEditTarget) { target in
            let title: String = switch target {
            case .squeeze: "Profile Squeeze"
            case .doubleTap: "Profile Double-tap"
            case .functionKey(let key): "Profile \(key.title)"
            }
            let initial: Action = switch target {
            case .squeeze: draft.pencilGestures.squeezeAction
            case .doubleTap: draft.pencilGestures.doubleTapAction
            case .functionKey(let key):
                draft.functionKeyActions[key.rawValue]
                    ?? .key(KeyCombo(keyCode: key.virtualKeyCode, modifiers: key.modifierMask.rawValue))
            }
            ActionEditorSheet(
                title: title,
                initialAction: initial,
                embeddedInNavigation: true,
                onTest: onTestAction,
                onSave: { updated in
                    switch target {
                    case .squeeze:
                        draft.pencilGestures.squeezeAction = updated
                    case .doubleTap:
                        draft.pencilGestures.doubleTapAction = updated
                    case .functionKey(let key):
                        draft.functionKeyActions[key.rawValue] = updated
                    }
                }
            )
        }
    }
}

// MARK: - ExpressKeys Customization Views

private struct ExpressKeysEditorView: View {
    @ObservedObject var coordinator: SessionCoordinator
    @ObservedObject private var store = ExpressKeysStore.shared
    @AppStorage("vpad.ui.railCollapsed") private var railCollapsed = false
    @AppStorage("vpad.ui.railOnRight") private var railOnRight = false
    @State private var editingSlot: ExpressKeySlot?
    @State private var addingNewSlot = false

    var body: some View {
        ZStack {
            Color.clear.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HardwarePanelCard(title: "Sidebar Layout") {
                        HardwareToggleRow(
                            title: "Show Side ExpressKeys",
                            subtitle: "Hide to expand touch canvas across the full width.",
                            isOn: Binding(
                                get: { !railCollapsed },
                                set: { railCollapsed = !$0 }
                            )
                        )
                        HardwareDivider()
                        HardwareToggleRow(
                            title: "Show Jog Wheel",
                            subtitle: "Circular brush size, zoom, and scroll dial.",
                            isOn: $store.showTouchRing
                        )
                        HardwareDivider()
                        HardwareToggleRow(
                            title: "Dock on Right Side",
                            subtitle: "Mirror tool pod to match left-handed grip.",
                            isOn: $railOnRight
                        )
                    }

                    HardwarePanelCard(title: "Configured Keys", badge: "\(store.slots.count)") {
                        HStack(spacing: 8) {
                            HardwareKeycapButton(isActive: true, cornerRadius: 9) {
                                addingNewSlot = true
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "plus")
                                        .font(.system(size: 11, weight: .semibold))
                                    Text("Add Key")
                                        .font(.system(size: 12, weight: .semibold))
                                }
                                .foregroundStyle(HardwarePalette.cyan)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                            }

                            HardwareKeycapButton(cornerRadius: 9) {
                                store.resetDefaults()
                            } label: {
                                Text("Reset Defaults")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(.white.opacity(0.84))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                            }
                        }

                        if store.slots.isEmpty {
                            HardwareDivider()
                            Text("No keys configured. Add a key above or reset defaults.")
                                .font(.system(size: 12))
                                .foregroundStyle(.white.opacity(0.55))
                        } else {
                            HardwareDivider()
                            ForEach(Array(store.slots.enumerated()), id: \.element.id) { index, slot in
                                HStack(spacing: 8) {
                                    Button {
                                        editingSlot = slot
                                    } label: {
                                        HStack(spacing: 8) {
                                            if let symbol = slot.symbol, !symbol.isEmpty {
                                                Image(systemName: symbol)
                                                    .font(.system(size: 13, weight: .semibold))
                                                    .foregroundStyle(HardwarePalette.cyan)
                                                    .frame(width: 22)
                                            } else {
                                                Image(systemName: "square")
                                                    .font(.system(size: 12, weight: .medium))
                                                    .foregroundStyle(.white.opacity(0.45))
                                                    .frame(width: 22)
                                            }
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(slot.label)
                                                    .font(.system(size: 13.5, weight: .semibold))
                                                    .foregroundStyle(.white)
                                                Text(slot.subtitle)
                                                    .font(.system(size: 11))
                                                    .foregroundStyle(.white.opacity(0.54))
                                            }
                                            Spacer()
                                        }
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)

                                    HStack(spacing: 4) {
                                        Button {
                                            store.moveSlot(id: slot.id, direction: -1)
                                        } label: {
                                            Image(systemName: "chevron.up")
                                                .font(.system(size: 11, weight: .bold))
                                                .frame(width: 26, height: 26)
                                        }
                                        .buttonStyle(.plain)
                                        .disabled(index == 0)
                                        .opacity(index == 0 ? 0.25 : 0.85)

                                        Button {
                                            store.moveSlot(id: slot.id, direction: 1)
                                        } label: {
                                            Image(systemName: "chevron.down")
                                                .font(.system(size: 11, weight: .bold))
                                                .frame(width: 26, height: 26)
                                        }
                                        .buttonStyle(.plain)
                                        .disabled(index + 1 >= store.slots.count)
                                        .opacity(index + 1 >= store.slots.count ? 0.25 : 0.85)

                                        Button(role: .destructive) {
                                            store.deleteSlot(id: slot.id)
                                        } label: {
                                            Image(systemName: "trash")
                                                .font(.system(size: 11, weight: .bold))
                                                .foregroundStyle(HardwarePalette.danger)
                                                .frame(width: 26, height: 26)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.vertical, 4)

                                if index + 1 < store.slots.count {
                                    HardwareDivider()
                                }
                            }
                        }
                    }
                }
                .padding(16)
            }
        }
        .navigationTitle("ExpressKeys")
        .navigationBarTitleDisplayMode(.inline)
        .preferredColorScheme(.dark)
        .sheet(item: $editingSlot) { slot in
            ExpressKeySlotEditorSheet(
                initialSlot: slot,
                isNew: false,
                onTestAction: { action in coordinator.executeAction(action) },
                onSave: { updated in store.updateSlot(updated) },
                onDelete: { store.deleteSlot(id: slot.id) }
            )
        }
        .sheet(isPresented: $addingNewSlot) {
            ExpressKeySlotEditorSheet(
                initialSlot: ExpressKeySlot(
                    label: "Brush",
                    symbol: "paintbrush.pointed",
                    kind: .action(.toggleTool("brush"))
                ),
                isNew: true,
                onTestAction: { action in coordinator.executeAction(action) },
                onSave: { created in store.addSlot(created) },
                onDelete: nil
            )
        }
    }
}

private struct ExpressKeySlotEditorSheet: View {
    let isNew: Bool
    let onTestAction: (Action) -> Void
    let onSave: (ExpressKeySlot) -> Void
    let onDelete: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var label: String
    @State private var symbol: String
    @State private var isModifier: Bool
    @State private var modifierMaskRaw: UInt16
    @State private var action: Action
    @State private var showActionPicker = false

    private static let symbolChoices: [String] = [
        "paintbrush.pointed", "eraser", "arrow.uturn.backward", "arrow.uturn.forward",
        "magnifyingglass", "hand.raised", "scissors", "square.on.square",
        "command", "shift", "option", "control", "sparkles", "bolt.fill"
    ]

    init(
        initialSlot: ExpressKeySlot,
        isNew: Bool,
        onTestAction: @escaping (Action) -> Void,
        onSave: @escaping (ExpressKeySlot) -> Void,
        onDelete: (() -> Void)?
    ) {
        self.isNew = isNew
        self.onTestAction = onTestAction
        self.onSave = onSave
        self.onDelete = onDelete
        _label = State(initialValue: initialSlot.label)
        _symbol = State(initialValue: initialSlot.symbol ?? "")
        switch initialSlot.kind {
        case .modifier(let raw):
            _isModifier = State(initialValue: true)
            _modifierMaskRaw = State(initialValue: raw)
            _action = State(initialValue: .key(KeyCombo(keyCode: VPadKeycode.z, modifiers: ModifierMask.command.rawValue)))
        case .action(let existing):
            _isModifier = State(initialValue: false)
            _modifierMaskRaw = State(initialValue: ModifierMask.command.rawValue)
            _action = State(initialValue: existing)
        }
        self.slotID = initialSlot.id
    }

    private let slotID: UUID

    var body: some View {
        NavigationStack {
            ZStack {
                HardwarePalette.chassis.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        HardwarePanelCard(title: "Appearance") {
                            Text("Key Label")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.white.opacity(0.6))
                            TextField("Label", text: $label)
                                .font(.system(size: 14, weight: .medium))
                                .padding(10)
                                .liquidGlass(in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                            Text("Icon Symbol")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.white.opacity(0.6))
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 6) {
                                    HardwareKeycapButton(isActive: symbol.isEmpty, cornerRadius: 8) {
                                        symbol = ""
                                    } label: {
                                        Text("None")
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundStyle(symbol.isEmpty ? HardwarePalette.cyan : .white.opacity(0.75))
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 7)
                                    }
                                    ForEach(Self.symbolChoices, id: \.self) { candidate in
                                        let chosen = symbol == candidate
                                        HardwareKeycapButton(isActive: chosen, cornerRadius: 8) {
                                            symbol = candidate
                                        } label: {
                                            Image(systemName: candidate)
                                                .font(.system(size: 13, weight: .semibold))
                                                .foregroundStyle(chosen ? HardwarePalette.cyan : .white.opacity(0.85))
                                                .frame(width: 34, height: 32)
                                        }
                                    }
                                }
                            }
                        }

                        HardwarePanelCard(title: "Behavior") {
                            HStack(spacing: 6) {
                                HardwareKeycapButton(isActive: !isModifier, cornerRadius: 8) {
                                    isModifier = false
                                } label: {
                                    Text("Tap Action")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(!isModifier ? HardwarePalette.cyan : .white.opacity(0.84))
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 8)
                                }
                                HardwareKeycapButton(isActive: isModifier, cornerRadius: 8) {
                                    isModifier = true
                                } label: {
                                    Text("Hold Modifier")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(isModifier ? HardwarePalette.cyan : .white.opacity(0.84))
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 8)
                                }
                            }

                            HardwareDivider()

                            if isModifier {
                                ForEach(ExpressKeysStore.modifierChoices, id: \.mask.rawValue) { choice in
                                    let selected = modifierMaskRaw == choice.mask.rawValue
                                    HardwareKeycapButton(isActive: selected, cornerRadius: 8) {
                                        modifierMaskRaw = choice.mask.rawValue
                                        if label.trimmingCharacters(in: .whitespaces).isEmpty {
                                            label = choice.title
                                        }
                                    } label: {
                                        HStack {
                                            if let sym = choice.symbol {
                                                Image(systemName: sym)
                                                    .font(.system(size: 12.5, weight: .semibold))
                                            }
                                            Text(choice.title)
                                                .font(.system(size: 13, weight: .medium))
                                            Spacer()
                                            if selected {
                                                Image(systemName: "checkmark")
                                                    .font(.system(size: 12, weight: .bold))
                                                    .foregroundStyle(HardwarePalette.cyan)
                                            }
                                        }
                                        .foregroundStyle(.white.opacity(0.92))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 9)
                                    }
                                }
                            } else {
                                Button {
                                    showActionPicker = true
                                } label: {
                                    HardwareNavRow(
                                        title: "Assigned Action",
                                        valueText: ActionDisplayFormatter.describe(action)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        if !isNew, let onDelete {
                            HardwareKeycapButton(accent: HardwarePalette.danger, cornerRadius: 10) {
                                onDelete()
                                dismiss()
                            } label: {
                                HStack {
                                    Spacer()
                                    Text("Delete Key")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(HardwarePalette.danger)
                                    Spacer()
                                }
                                .padding(.vertical, 12)
                            }
                        }
                    }
                    .padding(16)
                }
            }
            .navigationTitle(isNew ? "New ExpressKey" : "Edit ExpressKey")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let cleanLabel = label.trimmingCharacters(in: .whitespacesAndNewlines)
                        let resolvedLabel = cleanLabel.isEmpty ? "Key" : cleanLabel
                        let cleanSymbol = symbol.trimmingCharacters(in: .whitespacesAndNewlines)
                        let nextSlot = ExpressKeySlot(
                            id: slotID,
                            label: resolvedLabel,
                            symbol: cleanSymbol.isEmpty ? nil : cleanSymbol,
                            kind: isModifier ? .modifier(modifierMaskRaw) : .action(action)
                        )
                        onSave(nextSlot)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .foregroundStyle(HardwarePalette.cyan)
                }
            }
            .navigationDestination(isPresented: $showActionPicker) {
                ActionEditorSheet(
                    title: "ExpressKey Action",
                    initialAction: action,
                    embeddedInNavigation: true,
                    onTest: onTestAction,
                    onSave: { updated in action = updated }
                )
            }
        }
        .preferredColorScheme(.dark)
    }
}
