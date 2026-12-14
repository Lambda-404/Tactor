import SwiftUI
import VPadProtocol

enum SettingsCategory: String, CaseIterable, Identifiable, Hashable {
    case touchpad
    case pencil
    case areaMapping
    case shortcutsProfiles
    case connection
    case general

    var id: String { rawValue }

    var title: String {
        switch self {
        case .touchpad: return "Touchpad"
        case .pencil: return "Pencil"
        case .areaMapping: return "Area Mapping"
        case .shortcutsProfiles: return "Shortcuts & Profiles"
        case .connection: return "Connection"
        case .general: return "General"
        }
    }

    var symbol: String {
        switch self {
        case .touchpad: return "hand.point.up.left"
        case .pencil: return "applepencil.tip"
        case .areaMapping: return "aspectratio"
        case .shortcutsProfiles: return "slider.horizontal.2.square"
        case .connection: return "antenna.radiowaves.left.and.right"
        case .general: return "gearshape"
        }
    }
}

struct WorkspaceSettingsView: View {
    @ObservedObject var coordinator: SessionCoordinator
    @ObservedObject var pencil: PencilProManager
    @ObservedObject private var pencilInputStore = PencilSettingsStore.shared
    @ObservedObject private var touchpadStore = TouchpadSettingsStore.shared
    @ObservedObject private var pairingStore = PairingProfileStore.shared
    @ObservedObject private var guidedAccess = GuidedAccessMonitor.shared
    @ObservedObject private var gestureEngine = GestureEngine.shared
    @ObservedObject private var expressKeys = ExpressKeysStore.shared

    @Binding var keyboardMode: KeyboardMode
    @Binding var deepLinkCategory: SettingsCategory?
    @Binding var showExpressKeysEditor: Bool
    @Binding var showAreaMappingEditor: Bool
    @Binding var showPressureCurveEditor: Bool

    let onScanPairingCode: () -> Void
    let onOpenConnectionOptions: () -> Void
    let onShowAccessibilitySteps: () -> Void
    let onClose: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @AppStorage("vpad.ui.railCollapsed") private var railCollapsed = false
    @AppStorage("vpad.ui.railOnRight") private var railOnRight = false
    @AppStorage(TactorAppearanceMode.storageKey) private var appearanceRaw = TactorAppearanceMode.system.rawValue

    @State private var path: [SettingsCategory] = []
    @State private var showFunctionPad = false
    @State private var showDiagnostics = false
    @State private var showTechnicalDetails = false
    @State private var copiedSupportInfo = false
    @State private var mode: TransportMode
    @State private var host: String
    @State private var profileEditRequest: ProfileEditRequest?
    @State private var pencilActionTarget: PencilActionTarget?
    @State private var gesturePatternRequest: GesturePatternRequest?

    private var palette: TactorPalette {
        TactorPalette.resolved(for: colorScheme, contrast: colorSchemeContrast)
    }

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
        deepLinkCategory: Binding<SettingsCategory?> = .constant(nil),
        showExpressKeysEditor: Binding<Bool> = .constant(false),
        showAreaMappingEditor: Binding<Bool> = .constant(false),
        showPressureCurveEditor: Binding<Bool> = .constant(false),
        onScanPairingCode: @escaping () -> Void = {},
        onOpenConnectionOptions: @escaping () -> Void = {},
        onShowAccessibilitySteps: @escaping () -> Void = {},
        onClose: @escaping () -> Void
    ) {
        self.coordinator = coordinator
        self.pencil = pencil
        _keyboardMode = keyboardMode
        _deepLinkCategory = deepLinkCategory
        _showExpressKeysEditor = showExpressKeysEditor
        _showAreaMappingEditor = showAreaMappingEditor
        _showPressureCurveEditor = showPressureCurveEditor
        self.onScanPairingCode = onScanPairingCode
        self.onOpenConnectionOptions = onOpenConnectionOptions
        self.onShowAccessibilitySteps = onShowAccessibilitySteps
        self.onClose = onClose
        _mode = State(initialValue: coordinator.transportMode)
        _host = State(initialValue: coordinator.manualHost)
    }

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                WorkspaceHeaderBar(title: "Settings") {
                    Button("Close", action: onClose)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.energyBadgeInk)
                }
                categoryList
            }
            .background(palette.canvasChassis.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: SettingsCategory.self) { category in
                categoryDetail(for: category)
                    .toolbar(.hidden, for: .navigationBar)
            }
            .navigationDestination(isPresented: $showExpressKeysEditor) {
                ExpressKeysEditorView(coordinator: coordinator, onClose: onClose)
                    .toolbar(.hidden, for: .navigationBar)
            }
            .navigationDestination(item: $pencilActionTarget) { target in
                ActionEditorSheet(
                    title: target == .squeeze ? "Squeeze Binding" : "Double-tap Binding",
                    initialAction: target == .squeeze
                        ? pencil.gestureBindings.squeezeAction
                        : pencil.gestureBindings.doubleTapAction,
                    embeddedInNavigation: true,
                    isRemoteInputAllowed: coordinator.canAcceptRemoteInput,
                    isSqueezeBinding: target == .squeeze,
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
                .toolbar(.hidden, for: .navigationBar)
            }
            .navigationDestination(item: $gesturePatternRequest) { request in
                GesturePatternEditorSheet(
                    pattern: request.pattern,
                    isNew: request.isNew,
                    embeddedInNavigation: true,
                    coordinator: coordinator,
                    onSave: { updated in
                        gestureEngine.upsertPattern(
                            updated,
                            replacingID: request.isNew ? nil : request.pattern.id
                        )
                    },
                    onDelete: request.isNew ? nil : {
                        gestureEngine.removePattern(id: request.pattern.id)
                    }
                )
                .toolbar(.hidden, for: .navigationBar)
            }
            .navigationDestination(item: $profileEditRequest) { request in
                ProfileEditorView(
                    coordinator: coordinator,
                    pencil: pencil,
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
                .toolbar(.hidden, for: .navigationBar)
            }
        }
        .onAppear {
            applyDeepLinkIfPresent()
        }
        .onChange(of: deepLinkCategory) { _, _ in
            applyDeepLinkIfPresent()
        }
        .onChange(of: coordinator.transportMode) { _, next in mode = next }
        .onChange(of: coordinator.manualHost) { _, next in
            if host.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { host = next }
        }
        .sheet(isPresented: $showFunctionPad) {
            FunctionPadView(coordinator: coordinator)
                .presentationDetents([.medium, .large])
        }
    }

    private func applyDeepLinkIfPresent() {
        if let target = deepLinkCategory {
            path = [target]
            deepLinkCategory = nil
        }
    }

    // MARK: - Labeled Category List

    private var categoryList: some View {
        ScrollView {
            VStack(spacing: 10) {
                ForEach(SettingsCategory.allCases) { category in
                    Button {
                        path = [category]
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: category.symbol)
                                .font(.body.weight(.semibold))
                                .foregroundStyle(palette.energyBadgeInk)
                                .frame(width: 30, height: 30)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(palette.energyMid.opacity(palette.isDark ? 0.16 : 0.10))
                                )

                            VStack(alignment: .leading, spacing: 2) {
                                Text(category.title)
                                    .font(.body.weight(.medium))
                                    .foregroundStyle(palette.inkPrimary)
                                Text(summaryValue(for: category))
                                    .font(.footnote)
                                    .foregroundStyle(palette.inkSecondary)
                                    .lineLimit(1)
                            }

                            Spacer(minLength: 8)

                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(palette.inkMuted)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .frame(minHeight: 54)
                        .tactorSurface(.raised, cornerRadius: 14)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(category.title), \(summaryValue(for: category))")
                }
            }
            .padding(16)
        }
    }

    private func summaryValue(for category: SettingsCategory) -> String {
        switch category {
        case .touchpad:
            return "\(touchpadStore.settings.preset.title) · \(guidedAccess.preference.title)"
        case .pencil:
            let pct = Int((pencilInputStore.settings.stabilization * 100).rounded())
            return "\(pencilInputStore.effectivePressureCurveConfig.preset.title) · \(pct)% smooth"
        case .areaMapping:
            let mapping = coordinator.activeAreaMapping
            let mode = mapping.mappingMode == .forceProportions ? "Keep Aspect" : "Stretch"
            return "\(displayScopeLabel(mapping)) · \(mode)"
        case .shortcutsProfiles:
            return "\(coordinator.activeProfile.name) · \(expressKeys.resolvedSlots(for: coordinator.activeProfile.bundleIdentifier).count) keys"
        case .connection:
            return coordinator.presentationState.headline
        case .general:
            let appearance = TactorAppearanceMode(rawValue: appearanceRaw) ?? .system
            return "\(appearance.title) · Rail \(railOnRight ? "Right" : "Left")"
        }
    }

    @ViewBuilder
    private func categoryDetail(for category: SettingsCategory) -> some View {
        VStack(spacing: 0) {
            WorkspaceHeaderBar(
                title: category.title,
                showBack: true,
                onBack: {
                    if !path.isEmpty { path.removeLast() }
                }
            ) {
                Button("Close", action: onClose)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.energyBadgeInk)
            }

            ZStack {
                palette.canvasChassis.ignoresSafeArea()
                switch category {
                case .touchpad:
                    touchpadCategoryView
                case .pencil:
                    pencilCategoryView
                case .areaMapping:
                    areaMappingCategoryView
                case .shortcutsProfiles:
                    shortcutsProfilesCategoryView
                case .connection:
                    connectionCategoryView
                case .general:
                    generalCategoryView
                }
            }
        }
    }

    // MARK: - Touchpad Category

    private var touchpadCategoryView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                TouchpadSettingsView(embedded: true)

                gestureEngineCard
                gesturesCard
            }
            .padding(16)
        }
    }

    private var gestureEngineStatus: String {
        switch guidedAccess.preference {
        case .automatic:
            return "Auto (GA \(guidedAccess.isSystemGuidedAccessEnabled ? "On" : "Off"))"
        case .native:
            return "Full"
        case .safe:
            return "Safe"
        }
    }

    private var gestureEngineCard: some View {
        HardwarePanelCard(title: "Touch Gestures & Safety", badge: gestureEngineStatus) {
            HStack(spacing: 8) {
                ForEach(GestureModePreference.allCases) { item in
                    let selected = guidedAccess.preference == item
                    HardwareKeycapButton(isActive: selected, cornerRadius: 10) {
                        guidedAccess.setPreference(item)
                    } label: {
                        Text(item.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(selected ? palette.energyBadgeInk : palette.inkPrimary)
                            .frame(maxWidth: .infinity, minHeight: 40)
                    }
                }
            }

            Text(guidedAccess.preference.detail)
                .font(.footnote)
                .foregroundStyle(palette.inkSecondary)

            if guidedAccess.preference == .native,
               !guidedAccess.isSystemGuidedAccessEnabled {
                Text("iPadOS still intercepts 4/5-finger and edge swipes unless Guided Access is enabled.")
                    .font(.footnote)
                    .foregroundStyle(palette.statusWarning)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var gesturesCard: some View {
        HardwarePanelCard(title: "Gesture Reference & Custom Map") {
            ForEach(GestureEngine.bindings) { binding in
                VStack(alignment: .leading, spacing: 2) {
                    Text(binding.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.inkPrimary)
                    Text(binding.detail)
                        .font(.footnote)
                        .foregroundStyle(palette.inkSecondary)
                }
                HardwareDivider()
            }

            HStack {
                Text("Custom Gesture Map")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.inkSecondary)
                Spacer()
                HardwareKeycapButton(isActive: true, cornerRadius: 8) {
                    let usedIDs = Set(gestureEngine.patterns.map(\.id))
                    let nextID = (UInt16(1)...999).first { !usedIDs.contains($0) } ?? 1
                    gesturePatternRequest = GesturePatternRequest(
                        pattern: GesturePattern(id: nextID, tokens: [GestureToken.tap4.rawValue]),
                        isNew: true
                    )
                } label: {
                    Text("Add")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.energyBadgeInk)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                }

                HardwareKeycapButton(cornerRadius: 8) {
                    gestureEngine.resetPatternsToDefaults()
                } label: {
                    Text("Reset")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                }
            }

            if gestureEngine.patterns.isEmpty {
                Text("No custom gesture patterns configured.")
                    .font(.footnote)
                    .foregroundStyle(palette.inkSecondary)
            } else {
                ForEach(gestureEngine.patterns) { pattern in
                    let catalogEntry = coordinator.macGestureCatalog.first { Int($0.id) == Int(pattern.id) }
                    let primaryTitle = catalogEntry.map { "\($0.name) · \($0.summary)" } ?? "Mac Action #\(pattern.id)"
                    let sequenceTitle = GestureEngine.readableSequence(for: pattern.tokens)

                    HStack(spacing: 8) {
                        Button {
                            gesturePatternRequest = GesturePatternRequest(pattern: pattern, isNew: false)
                        } label: {
                            HStack(spacing: 8) {
                                Text("#\(pattern.id)")
                                    .font(.caption.weight(.bold).monospacedDigit())
                                    .foregroundStyle(palette.energyBadgeInk)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .tactorSurface(.elevated, cornerRadius: 6)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(sequenceTitle)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(palette.inkPrimary)
                                    Text(primaryTitle)
                                        .font(.caption)
                                        .foregroundStyle(palette.inkSecondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        HardwareKeycapButton(cornerRadius: 8) {
                            gestureEngine.triggerCustomGesture(id: pattern.id)
                        } label: {
                            Text("Test")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(palette.statusSuccess)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                        }
                    }
                    .padding(8)
                    .tactorSurface(.recessed, cornerRadius: 10)
                }
            }
        }
    }

    // MARK: - Pencil Category

    private var pencilCategoryView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HardwarePanelCard(title: "Trajectory Smoothing", badge: stabilizationLabel) {
                    HardwareSliderRow(
                        title: "Tremor Smoothing",
                        valueText: stabilizationLabel,
                        value: stabilizationBinding,
                        range: 0...1,
                        step: 0.05,
                        minLabel: "Direct 0%",
                        maxLabel: "Smooth 100%",
                        subtitle: "0% tracks raw Pencil coordinates. If strokes feel laggy, also check your Mac drawing app's brush stabilizer."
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
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(selected ? palette.energyBadgeInk : palette.inkPrimary)
                                    .frame(maxWidth: .infinity, minHeight: 36)
                            }
                        }
                    }
                }

                HardwarePanelCard(title: "Touch & Palm Rejection") {
                    HardwareToggleRow(
                        title: "Ignore all finger input on canvas",
                        subtitle: "ExpressKeys and side buttons stay active. Automatic palm rejection already pauses fingers for 0.8s while Pencil hovers or draws.",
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

                HardwarePanelCard(
                    title: "Pressure Curve",
                    badge: pencilInputStore.profilePressureCurveOverride != nil ? "Profile: \(coordinator.activeProfile.name)" : "Global"
                ) {
                    let effectiveCurve = pencilInputStore.effectivePressureCurveConfig
                    HStack(spacing: 6) {
                        ForEach([PressureCurveConfiguration.Preset.natural, .soft, .hard]) { preset in
                            let selected = effectiveCurve.preset == preset
                            HardwareKeycapButton(isActive: selected, cornerRadius: 8) {
                                if coordinator.activeProfile.bundleIdentifier == "*" {
                                    var next = pencilInputStore.settings
                                    next.pressureCurveConfig.selectPreset(preset)
                                    pencilInputStore.update(next)
                                } else {
                                    var updated = coordinator.activeProfile
                                    updated.pressureCurve.selectPreset(preset)
                                    coordinator.saveProfile(updated)
                                }
                            } label: {
                                Text(preset.title)
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(selected ? palette.energyBadgeInk : palette.inkPrimary)
                                    .frame(maxWidth: .infinity, minHeight: 36)
                            }
                        }
                    }

                    HardwareDivider()

                    Button {
                        showPressureCurveEditor = true
                    } label: {
                        HardwareNavRow(
                            title: "Open Pressure Curve Editor",
                            valueText: effectiveCurve.preset.title,
                            subtitle: "Fine-tune curve and test with a local preview stroke."
                        )
                    }
                    .buttonStyle(.plain)
                }

                HardwarePanelCard(title: "Apple Pencil Gestures") {
                    Text("Squeeze Action")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(palette.inkSecondary)
                    HStack(spacing: 6) {
                        ForEach(SqueezeMode.allCases) { item in
                            let selected = pencil.squeezeMode == item
                            HardwareKeycapButton(isActive: selected, cornerRadius: 8) {
                                pencil.squeezeMode = item
                            } label: {
                                Text(item.title)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(selected ? palette.energyBadgeInk : palette.inkPrimary)
                                    .lineLimit(1)
                                    .frame(maxWidth: .infinity, minHeight: 38)
                                    .padding(.horizontal, 4)
                            }
                        }
                    }

                    if pencil.squeezeMode == .radialPalette {
                        HardwareDivider()
                        HardwareToggleRow(
                            title: "Include Undo in Tool Dial",
                            subtitle: "Replaces Eyedropper in the 3-slot squeeze dial.",
                            isOn: Binding(
                                get: { UserDefaults.standard.bool(forKey: "vpad.pencil.radialIncludeUndo") },
                                set: { UserDefaults.standard.set($0, forKey: "vpad.pencil.radialIncludeUndo") }
                            )
                        )
                    } else if pencil.squeezeMode == .customAction {
                        HardwareDivider()
                        let isOverride = coordinator.activeProfile.bundleIdentifier != "*"
                        Button {
                            pencilActionTarget = .squeeze
                        } label: {
                            HardwareNavRow(
                                title: "Squeeze Binding",
                                valueText: ActionDisplayFormatter.describe(pencil.effectiveGestureBindings.squeezeAction),
                                subtitle: isOverride ? "Override: \(coordinator.activeProfile.name)" : "Global default"
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    HardwareDivider()

                    let isOverride = coordinator.activeProfile.bundleIdentifier != "*"
                    Button {
                        pencilActionTarget = .doubleTap
                    } label: {
                        HardwareNavRow(
                            title: "Double-tap Binding",
                            valueText: ActionDisplayFormatter.describe(pencil.effectiveGestureBindings.doubleTapAction),
                            subtitle: isOverride ? "Override: \(coordinator.activeProfile.name)" : "Global default"
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(16)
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
        "\(Int((pencilInputStore.settings.stabilization * 100).rounded()))%"
    }

    // MARK: - Area Mapping Category

    private var areaMappingCategoryView: some View {
        let mapping = coordinator.activeAreaMapping
        let targetBounds = coordinator.resolvedTargetDisplayBounds(for: mapping)
        let activeNorm = mapping.activeTabletRect(for: targetBounds)
        let activePct = mapping.effectiveAreaPercentage(for: targetBounds)
        let isMissingDisplay = mapping.screenScope == .specificDisplay
            && mapping.targetDisplayID.map { id in
                !coordinator.availableDisplays.isEmpty && !coordinator.availableDisplays.contains { $0.displayID == id }
            } == true

        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HardwarePanelCard(title: "Mapping Preview", badge: coordinator.activeProfile.name) {
                    miniDualMappingPreview(
                        mapping: mapping,
                        activeNorm: activeNorm,
                        targetBounds: targetBounds
                    )

                    if isMissingDisplay {
                        HardwareDivider()
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(palette.statusWarning)
                            Text("Target display is disconnected. Choose another display in the editor.")
                                .font(.caption)
                                .foregroundStyle(palette.inkPrimary)
                        }
                    }
                }

                HardwarePanelCard(title: "Current Mapping") {
                    summaryRow("Display Target", value: displayScopeLabel(mapping))
                    HardwareDivider()
                    summaryRow("Aspect Mode", value: mapping.mappingMode == .forceProportions ? "Keep Aspect Ratio" : "Stretch to Fill")
                    HardwareDivider()
                    summaryRow("Active Pen Area", value: "\(activePct)% of mappable surface")
                    HardwareDivider()
                    summaryRow("Orientation", value: orientationSummary(mapping.effectiveOrientationDegrees))
                }

                if coordinator.canAcceptRemoteInput {
                    HardwarePanelCard(title: "Quick Corner Check", badge: "Pointer Only") {
                        HStack(spacing: 6) {
                            ForEach(MappingCornerPoint.allCases) { point in
                                HardwareKeycapButton(cornerRadius: 8) {
                                    let pt = point.normalizedPoint(in: activeNorm)
                                    UDPClient.shared.send(VPadPacket.stylusHover(
                                        x: Float32(pt.x),
                                        y: Float32(pt.y),
                                        tiltX: 0,
                                        tiltY: 0,
                                        rollAngle: 0,
                                        phase: .moved,
                                        modifiers: 0
                                    ))
                                } label: {
                                    Text(point.shortLabel)
                                        .font(.caption.weight(.semibold))
                                        .frame(maxWidth: .infinity, minHeight: 34)
                                }
                            }
                        }
                    }
                }

                Button {
                    showAreaMappingEditor = true
                } label: {
                    Text("Edit Area Mapping…")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(palette.inkOnAccent)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(palette.energyMid)
                        )
                }
                .buttonStyle(.plain)
            }
            .padding(16)
        }
    }

    private func miniDualMappingPreview(
        mapping: AreaMappingConfiguration,
        activeNorm: CGRect,
        targetBounds: CGRect
    ) -> some View {
        HStack(spacing: 12) {
            VStack(spacing: 4) {
                GeometryReader { geo in
                    let railStrip: CGFloat = railCollapsed ? 0 : 8
                    let padW = max(geo.size.width - railStrip - (railStrip > 0 ? 4 : 0), 20)
                    let aspect = max(CGFloat(coordinator.canvasAspectRatio), 0.5)
                    let w = min(padW, geo.size.height * aspect)
                    let h = w / aspect
                    let padX = (geo.size.width - (w + (railStrip > 0 ? railStrip + 4 : 0))) / 2
                    let canvasX = railOnRight ? padX : padX + (railStrip > 0 ? railStrip + 4 : 0)
                    let railX = railOnRight ? canvasX + w + 4 : padX
                    let y = (geo.size.height - h) / 2

                    ZStack(alignment: .topLeading) {
                        if railStrip > 0 {
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(palette.surfaceRaised)
                                .frame(width: railStrip, height: h)
                                .offset(x: railX, y: y)
                        }

                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(palette.surfaceRecessed)
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .strokeBorder(palette.boundary, lineWidth: 1)
                            )
                            .frame(width: w, height: h)
                            .offset(x: canvasX, y: y)

                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(palette.energyMid.opacity(0.24))
                            .overlay(
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .strokeBorder(palette.energyMid, lineWidth: 1.5)
                            )
                            .frame(width: max(activeNorm.width * w, 8), height: max(activeNorm.height * h, 8))
                            .offset(
                                x: canvasX + activeNorm.minX * w,
                                y: y + activeNorm.minY * h
                            )
                    }
                }
                .frame(height: 82)

                Text("iPad Surface")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(palette.inkSecondary)
            }

            Image(systemName: "arrow.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.inkMuted)

            VStack(spacing: 4) {
                GeometryReader { geo in
                    let screenAspect = max(targetBounds.width / max(targetBounds.height, 1), 0.5)
                    let w = min(geo.size.width, geo.size.height * screenAspect)
                    let h = w / screenAspect
                    let x = (geo.size.width - w) / 2
                    let y = (geo.size.height - h) / 2

                    ZStack(alignment: .topLeading) {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(palette.surfaceRecessed)
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .strokeBorder(palette.energyMid, lineWidth: 1.5)
                            )
                            .frame(width: w, height: h)
                            .offset(x: x, y: y)

                        Text(displayScopeLabel(mapping))
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                            .frame(width: w - 8, height: h - 4)
                            .offset(x: x + 4, y: y + 2)
                    }
                }
                .frame(height: 82)

                Text("Mac Target")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(palette.inkSecondary)
            }
        }
    }

    private func orientationSummary(_ degrees: Int) -> String {
        switch degrees {
        case 180: return "180° (Left-Handed)"
        case 90, 270: return "\(degrees)°"
        default: return "0° (Standard)"
        }
    }

    private func displayScopeLabel(_ mapping: AreaMappingConfiguration) -> String {
        if mapping.customRegion != nil {
            return "Custom Region"
        }
        switch mapping.screenScope {
        case .mainDisplay:
            return "Main Display"
        case .allDisplays:
            return coordinator.hostDisplayCount > 1 ? "All Displays (\(coordinator.hostDisplayCount))" : "All Displays"
        case .specificDisplay:
            if let id = mapping.targetDisplayID,
               let match = coordinator.availableDisplays.first(where: { $0.displayID == id }) {
                return match.name
            }
            return "Disconnected Display"
        }
    }

    // MARK: - Shortcuts & Profiles Category

    private var shortcutsProfilesCategoryView: some View {
        let profile = coordinator.activeProfile
        let overrides = profile.effectiveOverrides
        let effectivePressure = coordinator.effectivePressureCurve(for: profile)
        let effectiveArea = coordinator.effectiveAreaMapping(for: profile)
        let effectivePencil = pencil.effectiveGestureBindings
        let effectiveKeysCount = expressKeys.resolvedSlots(for: profile.bundleIdentifier).count
        let customKeys = expressKeys.hasOverride(for: profile.bundleIdentifier)

        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HardwarePanelCard(
                    title: "Active Profile",
                    badge: coordinator.lockedProfileBundleID == nil ? "Auto-switch" : "Pinned"
                ) {
                    HStack(spacing: 10) {
                        HardwareLED(
                            color: coordinator.lockedProfileBundleID == nil ? palette.statusSuccess : palette.tactileMid,
                            isLit: true
                        )
                        VStack(alignment: .leading, spacing: 2) {
                            Text(profile.name)
                                .font(.headline)
                                .foregroundStyle(palette.inkPrimary)
                            Text(coordinator.activeAppBundleID ?? "Follows frontmost Mac application")
                                .font(.caption.monospaced())
                                .foregroundStyle(palette.inkSecondary)
                        }
                        Spacer()
                    }

                    HardwareDivider()

                    HStack {
                        Text("Profile Selection")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(palette.inkPrimary)
                        Spacer()
                        Picker("Profile Selection", selection: Binding<String?>(
                            get: { coordinator.lockedProfileBundleID },
                            set: { coordinator.setLockedProfile($0) }
                        )) {
                            Text("Auto-switch by Mac app").tag(Optional<String>.none)
                            ForEach(coordinator.profileStore.profiles) { item in
                                Text("Pin: \(item.name)").tag(Optional(item.bundleIdentifier))
                            }
                        }
                        .tint(palette.energyMid)
                    }
                }

                HardwarePanelCard(
                    title: "Effective Profile Summary",
                    badge: profile.bundleIdentifier == "*" ? "Global" : profile.name
                ) {
                    effectiveSummaryRow(
                        domain: "Pressure Curve",
                        value: effectivePressure.preset.title,
                        isOverridden: profile.bundleIdentifier != "*" && overrides.pressureCurve
                    )
                    HardwareDivider()
                    effectiveSummaryRow(
                        domain: "Area Mapping",
                        value: effectiveArea.mappingMode == .forceProportions ? "Keep Aspect" : "Stretch",
                        isOverridden: profile.bundleIdentifier != "*" && overrides.areaMapping
                    )
                    HardwareDivider()
                    effectiveSummaryRow(
                        domain: "Pencil Squeeze",
                        value: ActionDisplayFormatter.describe(effectivePencil.squeezeAction),
                        isOverridden: profile.bundleIdentifier != "*" && overrides.pencilSqueeze
                    )
                    HardwareDivider()
                    effectiveSummaryRow(
                        domain: "Pencil Double-Tap",
                        value: ActionDisplayFormatter.describe(effectivePencil.doubleTapAction),
                        isOverridden: profile.bundleIdentifier != "*" && overrides.pencilDoubleTap
                    )
                    HardwareDivider()
                    effectiveSummaryRow(
                        domain: "ExpressKeys Rail",
                        value: "\(effectiveKeysCount) Keys",
                        isOverridden: customKeys
                    )
                }

                HardwarePanelCard(
                    title: "ExpressKeys & System Controls",
                    badge: "\(effectiveKeysCount) Keys"
                ) {
                    Button {
                        showExpressKeysEditor = true
                    } label: {
                        HardwareNavRow(
                            title: "Edit Global ExpressKeys",
                            valueText: "\(expressKeys.slots.count) Keys",
                            subtitle: "Add presets, reorder, or bind custom shortcuts and macros."
                        )
                    }
                    .buttonStyle(.plain)

                    HardwareDivider()

                    Button {
                        path = [.general]
                    } label: {
                        HardwareNavRow(
                            title: "Workspace Layout",
                            valueText: railCollapsed ? "Rail Hidden" : (railOnRight ? "Right Edge" : "Left Edge"),
                            subtitle: "Show or hide the ExpressKeys rail and Touch Ring in General."
                        )
                    }
                    .buttonStyle(.plain)

                    HardwareDivider()

                    Button {
                        showFunctionPad = true
                    } label: {
                        HardwareNavRow(
                            title: "System Controls (F1–F13)",
                            valueText: "Open Pad",
                            subtitle: "Brightness, Mission Control, media & volume keys (also in toolbar)."
                        )
                    }
                    .buttonStyle(.plain)
                }

                HardwarePanelCard(title: "Application Profiles", badge: "\(coordinator.profileStore.profiles.count)") {
                    HStack(spacing: 8) {
                        HardwareKeycapButton(isActive: true, cornerRadius: 10) {
                            let candidateBundle = coordinator.activeAppBundleID
                            let alreadyExists = candidateBundle.map { bid in
                                coordinator.profileStore.profiles.contains { $0.bundleIdentifier == bid }
                            } ?? false
                            let initialBundle = (alreadyExists ? nil : candidateBundle) ?? ""
                            let matchedApp = coordinator.macRunningApps.first { $0.bundleIdentifier == initialBundle }
                            let defaultName = matchedApp?.name
                                ?? initialBundle.split(separator: ".").last.map(String.init)
                                ?? "New App"
                            profileEditRequest = ProfileEditRequest(
                                profile: Profile(
                                    bundleIdentifier: initialBundle,
                                    name: defaultName,
                                    overrides: .inheritAll
                                ),
                                isNew: true
                            )
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "plus")
                                Text("New Profile")
                            }
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.energyBadgeInk)
                            .frame(maxWidth: .infinity, minHeight: 38)
                        }

                        HardwareKeycapButton(cornerRadius: 10) {
                            coordinator.resetProfiles()
                        } label: {
                            Text("Reset")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(palette.inkSecondary)
                                .padding(.horizontal, 14)
                                .frame(minHeight: 38)
                        }
                    }

                    HardwareDivider()

                    ForEach(Array(coordinator.profileStore.profiles.enumerated()), id: \.element.id) { idx, item in
                        let isActive = item.bundleIdentifier == coordinator.activeProfile.bundleIdentifier
                        Button {
                            profileEditRequest = ProfileEditRequest(profile: item, isNew: false)
                        } label: {
                            HStack(spacing: 10) {
                                HardwareLED(color: palette.statusSuccess, isLit: isActive, size: 6)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.name)
                                        .font(.body.weight(.medium))
                                        .foregroundStyle(palette.inkPrimary)
                                    Text(item.bundleIdentifier)
                                        .font(.caption.monospaced())
                                        .foregroundStyle(palette.inkSecondary)
                                }
                                Spacer()
                                if expressKeys.hasOverride(for: item.bundleIdentifier) {
                                    Text("Custom Keys")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(palette.energyBadgeInk)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 3)
                                        .tactorSurface(.recessed, cornerRadius: 6)
                                }
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(palette.inkMuted)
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

    private func effectiveSummaryRow(domain: String, value: String, isOverridden: Bool) -> some View {
        HStack(spacing: 8) {
            Text(domain)
                .font(.subheadline)
                .foregroundStyle(palette.inkSecondary)
            Spacer()
            Text(value)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)
            Text(isOverridden ? "App override" : "Inherited")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(isOverridden ? palette.energyBadgeInk : palette.inkMuted)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(
                    Capsule(style: .continuous)
                        .fill(isOverridden
                              ? palette.energyMid.opacity(palette.isDark ? 0.16 : 0.10)
                              : palette.surfaceRecessed)
                )
        }
    }

    // MARK: - Connection Category

    private var connectionCategoryView: some View {
        let state = coordinator.presentationState
        let needsPairingPrimary = state.statusKind == .unpaired || state.statusKind == .pairingRequired

        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HardwarePanelCard(
                    title: "Current Mac",
                    badge: state.connectionBadge
                ) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(state.headline)
                            .font(.headline)
                            .foregroundStyle(palette.inkPrimary)
                        Text(state.detail)
                            .font(.subheadline)
                            .foregroundStyle(palette.inkSecondary)
                    }

                    HardwareDivider()

                    summaryRow(
                        "Active Route",
                        value: coordinator.isConnected ? coordinator.activeTransportRoute.displayName : "Not connected"
                    )
                    summaryRow("Preferred Transport", value: coordinator.transportMode.title)

                    HardwareDivider()

                    if needsPairingPrimary {
                        Button {
                            onScanPairingCode()
                        } label: {
                            Label("Scan pairing code", systemImage: "qrcode.viewfinder")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(palette.inkOnAccent)
                                .frame(maxWidth: .infinity, minHeight: 42)
                                .background(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(palette.energyMid)
                                )
                        }
                        .buttonStyle(.plain)
                    } else {
                        HStack(spacing: 10) {
                            HardwareKeycapButton(cornerRadius: 10) {
                                onScanPairingCode()
                            } label: {
                                Label(
                                    state.pairingRecordState == .temporarySession ? "Save Pairing via QR" : "Switch Mac (QR)",
                                    systemImage: "qrcode.viewfinder"
                                )
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(palette.inkPrimary)
                                .frame(maxWidth: .infinity, minHeight: 42)
                            }

                            if pairingStore.profile != nil {
                                HardwareKeycapButton(accent: palette.statusDanger, cornerRadius: 10) {
                                    coordinator.forgetPairedMac()
                                    onClose()
                                } label: {
                                    Text("Forget")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(palette.statusDanger)
                                        .padding(.horizontal, 14)
                                        .frame(minHeight: 42)
                                }
                            }
                        }
                    }

                    if state.statusKind == .accessibilityDenied {
                        Button {
                            onShowAccessibilitySteps()
                        } label: {
                            Text("Show Accessibility Steps")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(palette.energyBadgeInk)
                                .frame(maxWidth: .infinity, minHeight: 40)
                        }
                        .buttonStyle(HardwareKeycapStyle(cornerRadius: 10))
                    } else if state.statusKind == .permissionTimeout {
                        Button {
                            coordinator.recheckHostPermissions()
                        } label: {
                            Text("Check Permissions Again")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(palette.energyBadgeInk)
                                .frame(maxWidth: .infinity, minHeight: 40)
                        }
                        .buttonStyle(HardwareKeycapStyle(cornerRadius: 10))
                    }
                }

                HardwarePanelCard(title: "Transport") {
                    ForEach(TransportMode.allCases) { item in
                        let selected = mode == item
                        HardwareKeycapButton(isActive: selected, cornerRadius: 10) {
                            mode = item
                        } label: {
                            HStack(spacing: 10) {
                                HardwareLED(color: palette.energyMid, isLit: selected, size: 6)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(palette.inkPrimary)
                                    Text(item.detail)
                                        .font(.footnote)
                                        .foregroundStyle(palette.inkSecondary)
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
                            .font(.body.monospaced())
                            .foregroundStyle(palette.inkPrimary)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.numbersAndPunctuation)
                            .padding(11)
                            .tactorSurface(.recessed, cornerRadius: 8)
                    }

                    let connectDisabled = mode == .direct && host.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    Button {
                        coordinator.applyConnection(mode: mode, host: host)
                    } label: {
                        Text(coordinator.isConnected ? "Reconnect" : "Connect")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(connectDisabled ? palette.inkMuted : palette.inkOnAccent)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(connectDisabled ? palette.surfaceRaised : palette.energyMid)
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(connectDisabled)
                }

                HardwarePanelCard(title: "Diagnostics") {
                    DisclosureGroup("Show Diagnostics", isExpanded: $showDiagnostics) {
                        VStack(spacing: 8) {
                            summaryRow("State", value: state.headline)
                            HardwareDivider()
                            summaryRow("Remote IP", value: coordinator.remoteHost ?? "No data", monospaced: true)
                            HardwareDivider()
                            summaryRow(
                                "UDP RTT",
                                value: coordinator.udpLatencyMilliseconds.map { String(format: "%.1f ms", $0) } ?? "No data",
                                monospaced: true
                            )
                            HardwareDivider()
                            summaryRow(
                                "TCP RTT",
                                value: coordinator.latencyMilliseconds.map { String(format: "%.1f ms", $0) } ?? "No data",
                                monospaced: true
                            )
                            HardwareDivider()
                            summaryRow("Dropped (this session)", value: "\(coordinator.droppedPackets)", monospaced: true)
                            HardwareDivider()
                            summaryRow(
                                "Last UDP Nonce",
                                value: coordinator.lastUDPNonce.map { "\($0)" } ?? "No data",
                                monospaced: true
                            )
                            if let diag = coordinator.lastConnectionDiagnostic {
                                HardwareDivider()
                                Text(diag)
                                    .font(.footnote.monospaced())
                                    .foregroundStyle(palette.statusWarning)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        .padding(.top, 8)
                    }
                    .tint(palette.energyMid)
                }
            }
            .padding(16)
        }
    }

    // MARK: - General Category

    private var generalCategoryView: some View {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"

        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HardwarePanelCard(title: "Appearance") {
                    Text("Follow system appearance or pin Light or Dark mode.")
                        .font(.footnote)
                        .foregroundStyle(palette.inkSecondary)
                    TactorAppearancePicker()
                }

                HardwarePanelCard(title: "Workspace Layout") {
                    HardwareToggleRow(
                        title: "Show ExpressKeys Rail",
                        subtitle: "Keep quick shortcuts alongside the touch surface.",
                        isOn: Binding(
                            get: { !railCollapsed },
                            set: { railCollapsed = !$0 }
                        )
                    )
                    HardwareDivider()
                    HardwareToggleRow(
                        title: "Show Touch Ring",
                        subtitle: "Circular dial for brush size, zoom, and scrolling.",
                        isOn: $expressKeys.showTouchRing
                    )
                    HardwareDivider()
                    HardwareToggleRow(
                        title: "Dock ExpressKeys on Right",
                        subtitle: "Place the ExpressKeys rail on the right edge for left-handed grip.",
                        isOn: $railOnRight
                    )
                    HardwareDivider()
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Default Keyboard Mode")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(palette.inkPrimary)
                        HStack(spacing: 6) {
                            ForEach(KeyboardMode.allCases) { item in
                                let selected = keyboardMode == item
                                let label: String = switch item {
                                case .off: "Off"
                                case .software: "On-Screen"
                                case .hardware: "Hardware"
                                }
                                HardwareKeycapButton(isActive: selected, cornerRadius: 8) {
                                    keyboardMode = item
                                } label: {
                                    Text(label)
                                        .font(.footnote.weight(.semibold))
                                        .foregroundStyle(selected ? palette.energyBadgeInk : palette.inkPrimary)
                                        .frame(maxWidth: .infinity, minHeight: 38)
                                }
                            }
                        }
                    }
                }

                HardwarePanelCard(title: "About Tactor", badge: "v\(version) (\(build))") {
                    DisclosureGroup("Technical Details", isExpanded: $showTechnicalDetails) {
                        VStack(alignment: .leading, spacing: 10) {
                            summaryRow("Version", value: "\(version) (\(build))", monospaced: true)
                            HardwareDivider()
                            summaryRow("Protocol", value: "v2 · 28B VPadPacket", monospaced: true)
                            HardwareDivider()
                            summaryRow("Security", value: "Ed25519 + X25519 + AES-GCM", monospaced: true)
                            HardwareDivider()
                            Text("USB Cable uses a direct usbmuxd tunnel; Wi-Fi uses encrypted 240 Hz UDP datagrams.")
                                .font(.footnote)
                                .foregroundStyle(palette.inkSecondary)

                            HardwareKeycapButton(cornerRadius: 9) {
                                let supportText = """
                                Tactor v\(version) (\(build))
                                Route: \(coordinator.presentationState.activeRouteLabel)
                                Status: \(coordinator.presentationState.headline)
                                Host Permission: \(coordinator.hostPermissionStatus.rawValue)
                                Protocol: v2 · 28B VPadPacket
                                Security: Ed25519 + X25519 + AES-GCM
                                """
                                UIPasteboard.general.string = supportText
                                copiedSupportInfo = true
                                Task { @MainActor in
                                    try? await Task.sleep(for: .seconds(2))
                                    copiedSupportInfo = false
                                }
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: copiedSupportInfo ? "checkmark" : "doc.on.doc")
                                    Text(copiedSupportInfo ? "Copied Support Info" : "Copy Support Info")
                                }
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(copiedSupportInfo ? palette.statusSuccess : palette.energyBadgeInk)
                                .frame(maxWidth: .infinity, minHeight: 36)
                            }
                        }
                        .padding(.top, 8)
                    }
                    .tint(palette.energyBadgeInk)
                }
            }
            .padding(16)
        }
    }

    private func summaryRow(_ label: String, value: String, monospaced: Bool = false) -> some View {
        HStack {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(palette.inkSecondary)
            Spacer()
            Text(value)
                .font(monospaced ? .subheadline.weight(.semibold).monospacedDigit() : .subheadline.weight(.semibold))
                .foregroundStyle(palette.inkPrimary)
        }
    }
}

// MARK: - Pressure Curve Graph Editor

struct PressureCurveEditorView: View {
    @Binding var config: PressureCurveConfiguration
    var liveInputPressure: Float32? = nil
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    private var palette: TactorPalette {
        TactorPalette.resolved(for: colorScheme, contrast: colorSchemeContrast)
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                ForEach(PressureCurveConfiguration.Preset.allCases) { preset in
                    let selected = config.preset == preset
                    HardwareKeycapButton(isActive: selected, cornerRadius: 8) {
                        if preset == .custom {
                            config.updateControlPoints(p1: config.controlPoint1, p2: config.controlPoint2)
                        } else {
                            config.selectPreset(preset)
                        }
                    } label: {
                        Text(preset.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(selected ? palette.energyBadgeInk : palette.inkPrimary)
                            .frame(maxWidth: .infinity, minHeight: 36)
                    }
                }
            }

            VStack(spacing: 4) {
                HStack(alignment: .center, spacing: 6) {
                    Text("Output\n100%\n\n0%")
                        .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(palette.inkMuted)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 40)

                    GeometryReader { geo in
                        let size = min(geo.size.width, geo.size.height)
                        ZStack {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(palette.surfaceRecessed)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .strokeBorder(palette.boundary, lineWidth: 1)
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
                            .stroke(palette.boundary.opacity(0.65), lineWidth: 1)

                            Path { path in
                                path.move(to: CGPoint(x: 0, y: size))
                                path.addLine(to: CGPoint(x: size, y: 0))
                            }
                            .stroke(palette.inkMuted.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))

                            Path { path in
                                path.move(to: CGPoint(x: 0, y: size))
                                for i in 1..<256 {
                                    let x = (CGFloat(i) / 255.0) * size
                                    let y = (1.0 - CGFloat(config.lookupTable[i])) * size
                                    path.addLine(to: CGPoint(x: x, y: y))
                                }
                            }
                            .stroke(
                                palette.energyMid,
                                style: StrokeStyle(lineWidth: 2.5, lineCap: .round)
                            )

                            if let live = liveInputPressure {
                                let clampedIn = min(max(CGFloat(live), 0), 1)
                                let out = CGFloat(config.apply(live))
                                Circle()
                                    .fill(palette.tactileMid)
                                    .overlay(Circle().stroke(palette.inkOnAccent, lineWidth: 1.5))
                                    .frame(width: 10, height: 10)
                                    .position(x: clampedIn * size, y: (1.0 - out) * size)
                            }

                            let cp1 = CGPoint(x: config.controlPoint1.x * size, y: (1.0 - config.controlPoint1.y) * size)
                            let cp2 = CGPoint(x: config.controlPoint2.x * size, y: (1.0 - config.controlPoint2.y) * size)

                            Circle()
                                .fill(palette.surfaceElevated)
                                .overlay(Circle().stroke(palette.energyMid, lineWidth: config.preset == .custom ? 2.5 : 1.5))
                                .frame(width: 18, height: 18)
                                .contentShape(Circle().scale(1.6))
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
                                .fill(palette.surfaceElevated)
                                .overlay(Circle().stroke(palette.energyMid, lineWidth: config.preset == .custom ? 2.5 : 1.5))
                                .frame(width: 18, height: 18)
                                .contentShape(Circle().scale(1.6))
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
                        .frame(width: size, height: size)
                        .frame(maxWidth: .infinity)
                    }
                    .frame(height: 148)
                }

                Text("Tip Pressure (0% → 100%)")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(palette.inkMuted)
                    .padding(.leading, 46)
            }
        }
    }
}

// MARK: - Profile Editor (with Optional Per-Profile ExpressKeys Layout & Pressure Preview)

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

    @ObservedObject var coordinator: SessionCoordinator
    @ObservedObject var pencil: PencilProManager
    @ObservedObject private var pencilInputStore = PencilSettingsStore.shared

    @State private var draft: Profile
    @State private var overrides: ProfileOverrideFlags
    @State private var useCustomExpressKeys: Bool
    @State private var selectedExpressKeyIDs: [UUID]
    @State private var showPressureEditor = false
    @State private var showManualBundleID = false
    @State private var selectedFunctionKey: FunctionKey = .f1
    @State private var actionEditTarget: ActionEditTarget?

    let isNew: Bool
    let onTestAction: (Action) -> Void
    let onSave: (Profile) -> Void
    let onDelete: (() -> Void)?

    @ObservedObject private var expressKeys = ExpressKeysStore.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    private var palette: TactorPalette {
        TactorPalette.resolved(for: colorScheme, contrast: colorSchemeContrast)
    }

    init(
        coordinator: SessionCoordinator,
        pencil: PencilProManager,
        profile: Profile,
        isNew: Bool,
        onTestAction: @escaping (Action) -> Void,
        onSave: @escaping (Profile) -> Void,
        onDelete: (() -> Void)?
    ) {
        self.coordinator = coordinator
        self.pencil = pencil
        _draft = State(initialValue: profile)
        _overrides = State(initialValue: profile.effectiveOverrides)
        let store = ExpressKeysStore.shared
        let existingOverride = profile.bundleIdentifier != "*" ? store.profileOverrides[profile.bundleIdentifier] : nil
        _useCustomExpressKeys = State(initialValue: existingOverride != nil)
        _selectedExpressKeyIDs = State(initialValue: existingOverride ?? store.slots.map(\.id))
        _showManualBundleID = State(initialValue: coordinator.macRunningApps.isEmpty)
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

    private var isGlobalProfile: Bool {
        trimmedBundleID == "*"
    }

    private var canSave: Bool {
        !trimmedBundleID.isEmpty && !trimmedName.isEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
            WorkspaceHeaderBar(
                title: isNew ? "New Profile" : "Edit Profile",
                showBack: true,
                onBack: { dismiss() }
            ) {
                Button("Save") {
                    var normalized = draft
                    normalized.name = trimmedName
                    normalized.bundleIdentifier = trimmedBundleID
                    normalized.overrides = normalized.bundleIdentifier == "*" ? nil : overrides
                    if normalized.bundleIdentifier != "*" {
                        if useCustomExpressKeys && !selectedExpressKeyIDs.isEmpty {
                            expressKeys.setProfileOverride(selectedExpressKeyIDs, for: normalized.bundleIdentifier)
                        } else {
                            expressKeys.removeProfileOverride(for: normalized.bundleIdentifier)
                        }
                    }
                    onSave(normalized)
                    dismiss()
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(canSave ? palette.energyBadgeInk : palette.inkMuted)
                .disabled(!canSave)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HardwarePanelCard(title: "Application") {
                        VStack(alignment: .leading, spacing: 10) {
                            if isNew {
                                if !coordinator.macRunningApps.isEmpty {
                                    HStack {
                                        Text("Mac App")
                                            .font(.subheadline.weight(.medium))
                                            .foregroundStyle(palette.inkPrimary)
                                        Spacer()
                                        Menu {
                                            ForEach(coordinator.macRunningApps) { app in
                                                let configured = coordinator.profileStore.profiles.contains {
                                                    $0.bundleIdentifier == app.bundleIdentifier
                                                }
                                                Button {
                                                    draft.bundleIdentifier = app.bundleIdentifier
                                                    draft.name = app.name
                                                } label: {
                                                    Text(app.isActive
                                                         ? "\(app.name) (Active)\(configured ? " · Exists" : "")"
                                                         : "\(app.name)\(configured ? " · Exists" : "")")
                                                }
                                            }
                                        } label: {
                                            HStack(spacing: 5) {
                                                Text(trimmedBundleID.isEmpty ? "Choose Mac App" : trimmedName)
                                                Image(systemName: "chevron.up.chevron.down")
                                                    .font(.caption2.weight(.bold))
                                            }
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(palette.energyBadgeInk)
                                        }
                                    }
                                }

                                if let currentBundle = coordinator.activeAppBundleID,
                                   currentBundle != trimmedBundleID {
                                    let currentAppName = coordinator.macRunningApps
                                        .first { $0.bundleIdentifier == currentBundle }?.name
                                        ?? currentBundle.split(separator: ".").last.map(String.init)
                                        ?? "Current App"
                                    HardwareKeycapButton(isActive: true, cornerRadius: 8) {
                                        draft.bundleIdentifier = currentBundle
                                        draft.name = currentAppName
                                    } label: {
                                        HStack(spacing: 6) {
                                            Image(systemName: "macwindow")
                                            Text("Use Current Mac App (\(currentAppName))")
                                        }
                                        .font(.footnote.weight(.semibold))
                                        .foregroundStyle(palette.energyBadgeInk)
                                        .frame(maxWidth: .infinity, minHeight: 34)
                                    }
                                }
                            }

                            Text("Profile Name")
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(palette.inkSecondary)
                            TextField("Profile Name", text: $draft.name)
                                .font(.body)
                                .foregroundStyle(palette.inkPrimary)
                                .padding(10)
                                .tactorSurface(.recessed, cornerRadius: 8)

                            if !isNew {
                                Text("Bundle Identifier")
                                    .font(.footnote.weight(.medium))
                                    .foregroundStyle(palette.inkSecondary)
                                Text(isGlobalProfile ? "* (Default fallback)" : draft.bundleIdentifier)
                                    .font(.subheadline.monospaced())
                                    .foregroundStyle(palette.inkSecondary)
                                    .padding(10)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .tactorSurface(.recessed, cornerRadius: 8)
                                Text(isGlobalProfile
                                     ? "Applies when no app-specific profile matches."
                                     : "Bundle ID is locked after creation so edits update this profile in place.")
                                    .font(.caption)
                                    .foregroundStyle(palette.inkMuted)
                            } else {
                                DisclosureGroup("Advanced: Bundle Identifier", isExpanded: $showManualBundleID) {
                                    VStack(alignment: .leading, spacing: 6) {
                                        TextField("com.adobe.Photoshop", text: $draft.bundleIdentifier)
                                            .font(.subheadline.monospaced())
                                            .foregroundStyle(palette.inkPrimary)
                                            .textInputAutocapitalization(.never)
                                            .autocorrectionDisabled()
                                            .padding(10)
                                            .tactorSurface(.recessed, cornerRadius: 8)
                                        Text("Example: com.adobe.Photoshop or org.blenderfoundation.blender")
                                            .font(.caption)
                                            .foregroundStyle(palette.inkMuted)
                                    }
                                    .padding(.top, 6)
                                }
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(palette.inkSecondary)
                                .tint(palette.energyBadgeInk)
                            }
                        }
                    }

                    if !isGlobalProfile {
                        profileExpressKeysCard
                    }

                    HardwarePanelCard(
                        title: "Pressure Curve",
                        badge: isGlobalProfile
                            ? draft.pressureCurve.preset.title
                            : (overrides.pressureCurve ? "Override · \(draft.pressureCurve.preset.title)" : "Inherited")
                    ) {
                        if !isGlobalProfile {
                            inheritOverridePicker(
                                isOverridden: Binding(
                                    get: { overrides.pressureCurve },
                                    set: { next in
                                        overrides.pressureCurve = next
                                        if next {
                                            draft.pressureCurve = pencilInputStore.settings.pressureCurveConfig
                                        }
                                    }
                                ),
                                inheritedSummary: "Global: \(pencilInputStore.settings.pressureCurveConfig.preset.title)",
                                onRestore: {
                                    overrides.pressureCurve = false
                                    draft.pressureCurve = pencilInputStore.settings.pressureCurveConfig
                                }
                            )
                        }

                        if isGlobalProfile || overrides.pressureCurve {
                            if !isGlobalProfile { HardwareDivider() }
                            Button {
                                showPressureEditor = true
                            } label: {
                                HardwareNavRow(
                                    title: "Edit Profile Pressure Curve",
                                    valueText: draft.pressureCurve.preset.title,
                                    subtitle: "Includes test stroke preview and live Mac verification."
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    HardwarePanelCard(
                        title: "Pencil Pro",
                        badge: isGlobalProfile
                            ? nil
                            : ((overrides.pencilSqueeze || overrides.pencilDoubleTap) ? "Customized" : "Inherited")
                    ) {
                        if !isGlobalProfile {
                            inheritOverridePicker(
                                title: "Squeeze Action",
                                isOverridden: Binding(
                                    get: { overrides.pencilSqueeze },
                                    set: { next in
                                        overrides.pencilSqueeze = next
                                        if next {
                                            draft.pencilGestures.squeezeAction = pencil.gestureBindings.squeezeAction
                                        }
                                    }
                                ),
                                inheritedSummary: "Global: \(ActionDisplayFormatter.describe(pencil.gestureBindings.squeezeAction))",
                                onRestore: {
                                    overrides.pencilSqueeze = false
                                }
                            )
                        }

                        if isGlobalProfile || overrides.pencilSqueeze {
                            if overrides.pencilSqueeze && pencil.squeezeMode != .customAction {
                                HStack(alignment: .top, spacing: 8) {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(palette.statusWarning)
                                        .padding(.top, 2)
                                    VStack(alignment: .leading, spacing: 6) {
                                        Text("Pencil Squeeze is set to \(pencil.squeezeMode.title) in global Pencil settings, so this custom Squeeze action is currently inactive.")
                                            .font(.caption)
                                            .foregroundStyle(palette.inkPrimary)
                                        Button("Switch Squeeze Mode to Custom Action") {
                                            pencil.squeezeMode = .customAction
                                        }
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(palette.energyBadgeInk)
                                    }
                                }
                                .padding(10)
                                .tactorSurface(.recessed, cornerRadius: 8)
                            }

                            Button {
                                actionEditTarget = .squeeze
                            } label: {
                                HardwareNavRow(
                                    title: "Squeeze",
                                    valueText: ActionDisplayFormatter.describe(draft.pencilGestures.squeezeAction)
                                )
                            }
                            .buttonStyle(.plain)
                        }

                        HardwareDivider()

                        if !isGlobalProfile {
                            inheritOverridePicker(
                                title: "Double-tap Action",
                                isOverridden: Binding(
                                    get: { overrides.pencilDoubleTap },
                                    set: { next in
                                        overrides.pencilDoubleTap = next
                                        if next {
                                            draft.pencilGestures.doubleTapAction = pencil.gestureBindings.doubleTapAction
                                        }
                                    }
                                ),
                                inheritedSummary: "Global: \(ActionDisplayFormatter.describe(pencil.gestureBindings.doubleTapAction))",
                                onRestore: {
                                    overrides.pencilDoubleTap = false
                                }
                            )
                        }

                        if isGlobalProfile || overrides.pencilDoubleTap {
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
                    }

                    HardwarePanelCard(title: "Function Key Overrides") {
                        HStack {
                            Text("Target Key")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(palette.inkPrimary)
                            Spacer()
                            Picker("Function Key", selection: $selectedFunctionKey) {
                                ForEach(FunctionKey.allCases) { key in
                                    Text(key.title).tag(key)
                                }
                            }
                            .tint(palette.energyMid)
                        }

                        HardwareDivider()

                        let current = draft.functionKeyActions[selectedFunctionKey.rawValue]
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(selectedFunctionKey.title)
                                    .font(.subheadline.weight(.bold).monospaced())
                                    .foregroundStyle(palette.inkPrimary)
                                Text(current.map(ActionDisplayFormatter.describe) ?? "Default macOS key")
                                    .font(.footnote.monospaced())
                                    .foregroundStyle(palette.inkSecondary)
                            }
                            Spacer()
                            HardwareKeycapButton(isActive: true, cornerRadius: 8) {
                                actionEditTarget = .functionKey(selectedFunctionKey)
                            } label: {
                                Text("Edit")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(palette.energyBadgeInk)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                            }

                            if current != nil {
                                HardwareKeycapButton(accent: palette.statusDanger, cornerRadius: 8) {
                                    draft.functionKeyActions.removeValue(forKey: selectedFunctionKey.rawValue)
                                } label: {
                                    Text("Clear")
                                        .font(.footnote.weight(.semibold))
                                        .foregroundStyle(palette.statusDanger)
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
                                            .font(.footnote.weight(.bold).monospaced())
                                            .foregroundStyle(palette.tactileBadgeInk)
                                        Spacer()
                                        Text(ActionDisplayFormatter.describe(action))
                                            .font(.footnote.monospaced())
                                            .foregroundStyle(palette.inkSecondary)
                                    }
                                }
                            }
                        }
                    }

                    HardwarePanelCard(
                        title: "Mac Area Mapping",
                        badge: isGlobalProfile
                            ? nil
                            : (overrides.areaMapping ? "Override" : "Inherited")
                    ) {
                        if !isGlobalProfile {
                            inheritOverridePicker(
                                isOverridden: Binding(
                                    get: { overrides.areaMapping },
                                    set: { next in
                                        overrides.areaMapping = next
                                        if next {
                                            draft.areaMapping = coordinator.baseAreaMapping
                                        }
                                    }
                                ),
                                inheritedSummary: "Global: \(coordinator.baseAreaMapping.mappingMode == .forceProportions ? "Keep Aspect Ratio" : "Stretch to Fill")",
                                onRestore: {
                                    overrides.areaMapping = false
                                    draft.areaMapping = coordinator.baseAreaMapping
                                }
                            )
                        }

                        if isGlobalProfile || overrides.areaMapping {
                            if !isGlobalProfile { HardwareDivider() }
                            HStack(spacing: 6) {
                                HardwareKeycapButton(
                                    isActive: draft.areaMapping.mappingMode == .fullArea,
                                    cornerRadius: 8
                                ) {
                                    draft.areaMapping.mappingMode = .fullArea
                                } label: {
                                    Text("Stretch to Fill")
                                        .font(.footnote.weight(.semibold))
                                        .foregroundStyle(draft.areaMapping.mappingMode == .fullArea ? palette.energyBadgeInk : palette.inkPrimary)
                                        .frame(maxWidth: .infinity, minHeight: 36)
                                }
                                HardwareKeycapButton(
                                    isActive: draft.areaMapping.mappingMode == .forceProportions,
                                    cornerRadius: 8
                                ) {
                                    draft.areaMapping.mappingMode = .forceProportions
                                } label: {
                                    Text("Keep Aspect Ratio")
                                        .font(.footnote.weight(.semibold))
                                        .foregroundStyle(draft.areaMapping.mappingMode == .forceProportions ? palette.energyBadgeInk : palette.inkPrimary)
                                        .frame(maxWidth: .infinity, minHeight: 36)
                                }
                            }

                            HardwareDivider()
                            Text("Input Orientation")
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(palette.inkSecondary)
                            HStack(spacing: 6) {
                                ForEach([0, 90, 180, 270], id: \.self) { deg in
                                    let selected = draft.areaMapping.effectiveOrientationDegrees == deg
                                    HardwareKeycapButton(isActive: selected, cornerRadius: 8) {
                                        draft.areaMapping.rotation = TabletRotation(rawValue: deg) ?? .rotation0
                                        draft.areaMapping.isLeftHanded = (deg == 180)
                                    } label: {
                                        Text(deg == 180 ? "180° Left" : "\(deg)°")
                                            .font(.footnote.weight(.semibold).monospacedDigit())
                                            .foregroundStyle(selected ? palette.energyBadgeInk : palette.inkPrimary)
                                            .frame(maxWidth: .infinity, minHeight: 36)
                                    }
                                }
                            }
                        }
                    }

                    if !isNew, let onDelete {
                        HardwareKeycapButton(accent: palette.statusDanger, cornerRadius: 10) {
                            onDelete()
                            dismiss()
                        } label: {
                            HStack {
                                Spacer()
                                Text("Delete Profile")
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(palette.statusDanger)
                                Spacer()
                            }
                            .padding(.vertical, 12)
                        }
                    }
                }
                .padding(16)
            }
        }
        .background(palette.canvasChassis.ignoresSafeArea())
        .sheet(isPresented: $showPressureEditor) {
            PressureCurveSheetView(
                title: "Pressure Curve",
                contextLabel: "Profile: \(trimmedName.isEmpty ? "App" : trimmedName)",
                initialConfig: draft.pressureCurve,
                canVerifyOnMac: coordinator.canAcceptRemoteInput,
                onVerifySample: { pressure in
                    guard coordinator.canAcceptRemoteInput else { return }
                    UDPClient.shared.send(
                        VPadPacket.stylusStroke(
                            x: 0.5,
                            y: 0.5,
                            pressure: pressure,
                            tiltX: 0,
                            tiltY: 0,
                            rollAngle: 0,
                            phase: .moved,
                            modifiers: 0
                        )
                    )
                },
                onSave: { updated in
                    draft.pressureCurve = updated
                }
            )
        }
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
                isRemoteInputAllowed: coordinator.canAcceptRemoteInput,
                isSqueezeBinding: target == .squeeze,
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
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    @ViewBuilder
    private func inheritOverridePicker(
        title: String? = nil,
        isOverridden: Binding<Bool>,
        inheritedSummary: String,
        onRestore: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if let title {
                Text(title)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(palette.inkPrimary)
            }
            HStack(spacing: 6) {
                HardwareKeycapButton(isActive: !isOverridden.wrappedValue, cornerRadius: 8) {
                    isOverridden.wrappedValue = false
                } label: {
                    Text("Inherit Global")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(!isOverridden.wrappedValue ? palette.energyBadgeInk : palette.inkPrimary)
                        .frame(maxWidth: .infinity, minHeight: 32)
                }

                HardwareKeycapButton(isActive: isOverridden.wrappedValue, cornerRadius: 8) {
                    isOverridden.wrappedValue = true
                } label: {
                    Text("Override")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isOverridden.wrappedValue ? palette.energyBadgeInk : palette.inkPrimary)
                        .frame(maxWidth: .infinity, minHeight: 32)
                }

                if isOverridden.wrappedValue {
                    Button("Restore Inherited", action: onRestore)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.horizontal, 6)
                }
            }

            if !isOverridden.wrappedValue {
                Text(inheritedSummary)
                    .font(.caption)
                    .foregroundStyle(palette.inkSecondary)
            }
        }
    }

    private var profileExpressKeysCard: some View {
        let selectedSlots: [ExpressKeySlot] = selectedExpressKeyIDs.compactMap { id in
            expressKeys.slots.first(where: { $0.id == id })
        }
        let selectedSet = Set(selectedExpressKeyIDs)
        let unselectedSlots = expressKeys.slots.filter { !selectedSet.contains($0.id) }

        return HardwarePanelCard(
            title: "iPad ExpressKeys Layout",
            badge: useCustomExpressKeys ? "\(selectedSlots.count) Selected" : "Inherited"
        ) {
            HardwareToggleRow(
                title: "Custom Rail Layout for This App",
                subtitle: "Choose and reorder ExpressKeys from your saved keys when this app is active.",
                isOn: $useCustomExpressKeys
            )

            if useCustomExpressKeys {
                HardwareDivider()
                ForEach(Array(selectedSlots.enumerated()), id: \.element.id) { idx, slot in
                    HStack(spacing: 10) {
                        Button {
                            selectedExpressKeyIDs.removeAll { $0 == slot.id }
                        } label: {
                            HStack(spacing: 10) {
                                Text("\(idx + 1)")
                                    .font(.caption2.weight(.bold).monospacedDigit())
                                    .foregroundStyle(palette.energyBadgeInk)
                                    .frame(width: 20, height: 20)
                                    .background(
                                        Circle()
                                            .fill(palette.energyMid.opacity(palette.isDark ? 0.22 : 0.14))
                                    )
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(palette.energyMid)
                                Text(slot.label)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(palette.inkPrimary)
                                Text(slot.subtitle)
                                    .font(.caption)
                                    .foregroundStyle(palette.inkSecondary)
                                    .lineLimit(1)
                                Spacer()
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        Button {
                            guard idx > 0 else { return }
                            selectedExpressKeyIDs.swapAt(idx, idx - 1)
                        } label: {
                            Image(systemName: "chevron.up")
                                .font(.caption.weight(.bold))
                                .frame(width: 28, height: 28)
                        }
                        .buttonStyle(.plain)
                        .disabled(idx == 0)

                        Button {
                            guard idx + 1 < selectedExpressKeyIDs.count else { return }
                            selectedExpressKeyIDs.swapAt(idx, idx + 1)
                        } label: {
                            Image(systemName: "chevron.down")
                                .font(.caption.weight(.bold))
                                .frame(width: 28, height: 28)
                        }
                        .buttonStyle(.plain)
                        .disabled(idx + 1 >= selectedExpressKeyIDs.count)
                    }
                    .padding(.vertical, 4)
                }

                if !unselectedSlots.isEmpty {
                    HardwareDivider()
                    Text("Available Keys (tap to add)")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(palette.inkMuted)
                    ForEach(unselectedSlots) { slot in
                        Button {
                            selectedExpressKeyIDs.append(slot.id)
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "circle")
                                    .foregroundStyle(palette.inkMuted)
                                Text(slot.label)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(palette.inkSecondary)
                                Text(slot.subtitle)
                                    .font(.caption)
                                    .foregroundStyle(palette.inkMuted)
                                    .lineLimit(1)
                                Spacer()
                            }
                            .padding(.vertical, 4)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

// MARK: - ExpressKeys Customization Views

private struct ExpressKeysEditorView: View {
    @ObservedObject var coordinator: SessionCoordinator
    let onClose: () -> Void
    @ObservedObject private var store = ExpressKeysStore.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @State private var editingSlot: ExpressKeySlot?
    @State private var addingNewSlot = false
    @State private var recentlyDeleted: (slot: ExpressKeySlot, index: Int)?

    private var palette: TactorPalette {
        TactorPalette.resolved(for: colorScheme, contrast: colorSchemeContrast)
    }

    private var availablePresets: [ExpressKeySlot] {
        let existingIDs = Set(store.slots.map(\.id))
        return ExpressKeySlot.presetCatalog.filter { !existingIDs.contains($0.id) }
    }

    var body: some View {
        VStack(spacing: 0) {
            WorkspaceHeaderBar(
                title: "ExpressKeys",
                showBack: true,
                onBack: { dismiss() }
            ) {
                Button("Close", action: onClose)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.energyBadgeInk)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let deleted = recentlyDeleted {
                        HardwarePanelCard {
                            HStack(spacing: 10) {
                                Text("Deleted “\(deleted.slot.label)”")
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(palette.inkPrimary)
                                Spacer()
                                HardwareKeycapButton(isActive: true, cornerRadius: 8) {
                                    store.restoreSlot(deleted.slot, at: deleted.index)
                                    recentlyDeleted = nil
                                } label: {
                                    Text("Undo Delete")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(palette.energyBadgeInk)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                }
                            }
                        }
                    }

                    if !availablePresets.isEmpty {
                        HardwarePanelCard(title: "Quick Add Defaults") {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(availablePresets) { preset in
                                        HardwareKeycapButton(cornerRadius: 9) {
                                            store.ensureSlotPersisted(preset)
                                        } label: {
                                            HStack(spacing: 5) {
                                                Image(systemName: "plus")
                                                    .font(.caption.weight(.semibold))
                                                Text(preset.label)
                                                    .font(.subheadline.weight(.medium))
                                            }
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 7)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    HardwarePanelCard(title: "Configured Keys", badge: "\(store.slots.count)") {
                        HStack(spacing: 8) {
                            HardwareKeycapButton(isActive: true, cornerRadius: 9) {
                                addingNewSlot = true
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "plus")
                                    Text("Custom Key")
                                }
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(palette.energyBadgeInk)
                                .frame(maxWidth: .infinity, minHeight: 38)
                            }

                            HardwareKeycapButton(cornerRadius: 9) {
                                recentlyDeleted = nil
                                store.resetDefaults()
                            } label: {
                                Text("Reset Defaults")
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(palette.inkSecondary)
                                    .padding(.horizontal, 12)
                                    .frame(minHeight: 38)
                            }
                        }

                        if store.slots.isEmpty {
                            HardwareDivider()
                            Text("No keys configured. Add a key above or reset defaults.")
                                .font(.footnote)
                                .foregroundStyle(palette.inkSecondary)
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
                                                    .font(.subheadline.weight(.semibold))
                                                    .foregroundStyle(palette.energyBadgeInk)
                                                    .frame(width: 24)
                                            } else {
                                                Image(systemName: "square")
                                                    .font(.footnote.weight(.medium))
                                                    .foregroundStyle(palette.inkMuted)
                                                    .frame(width: 24)
                                            }
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(slot.label)
                                                    .font(.subheadline.weight(.semibold))
                                                    .foregroundStyle(palette.inkPrimary)
                                                Text(slot.subtitle)
                                                    .font(.caption)
                                                    .foregroundStyle(palette.inkSecondary)
                                            }
                                            Spacer()
                                        }
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)

                                    HStack(spacing: 2) {
                                        Button {
                                            store.moveSlot(id: slot.id, direction: -1)
                                        } label: {
                                            Image(systemName: "chevron.up")
                                                .font(.caption.weight(.bold))
                                                .foregroundStyle(palette.inkSecondary)
                                                .frame(width: 28, height: 28)
                                        }
                                        .buttonStyle(.plain)
                                        .disabled(index == 0)
                                        .opacity(index == 0 ? 0.25 : 0.88)

                                        Button {
                                            store.moveSlot(id: slot.id, direction: 1)
                                        } label: {
                                            Image(systemName: "chevron.down")
                                                .font(.caption.weight(.bold))
                                                .foregroundStyle(palette.inkSecondary)
                                                .frame(width: 28, height: 28)
                                        }
                                        .buttonStyle(.plain)
                                        .disabled(index + 1 >= store.slots.count)
                                        .opacity(index + 1 >= store.slots.count ? 0.25 : 0.88)
                                    }
                                    .padding(.horizontal, 4)
                                    .tactorSurface(.recessed, cornerRadius: 7)

                                    Button(role: .destructive) {
                                        recentlyDeleted = (slot, index)
                                        store.deleteSlot(id: slot.id)
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.caption.weight(.bold))
                                            .foregroundStyle(palette.statusDanger)
                                            .frame(width: 30, height: 30)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Delete \(slot.label)")
                                }
                                .padding(.vertical, 4)

                                if index + 1 < store.slots.count {
                                    HardwareDivider()
                                }
                            }
                        }
                    }

                    Text("To show, hide, or dock the ExpressKeys rail and Touch Ring, open General → Workspace Layout.")
                        .font(.caption)
                        .foregroundStyle(palette.inkMuted)
                        .padding(.horizontal, 4)
                }
                .padding(16)
            }
        }
        .background(palette.canvasChassis.ignoresSafeArea())
        .sheet(item: $editingSlot) { slot in
            ExpressKeySlotEditorSheet(
                initialSlot: slot,
                isNew: false,
                onTestAction: { action in coordinator.executeAction(action) },
                onSave: { updated in store.updateSlot(updated) },
                onDelete: {
                    if let idx = store.slots.firstIndex(where: { $0.id == slot.id }) {
                        recentlyDeleted = (slot, idx)
                    }
                    store.deleteSlot(id: slot.id)
                }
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
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    @State private var label: String
    @State private var symbol: String
    @State private var isModifier: Bool
    @State private var modifierMaskRaw: UInt16
    @State private var action: Action
    @State private var showActionPicker = false

    private var palette: TactorPalette {
        TactorPalette.resolved(for: colorScheme, contrast: colorSchemeContrast)
    }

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
                palette.canvasChassis.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        HardwarePanelCard(title: "Appearance") {
                            Text("Key Label")
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(palette.inkSecondary)
                            TextField("Label", text: $label)
                                .font(.body)
                                .foregroundStyle(palette.inkPrimary)
                                .padding(10)
                                .tactorSurface(.recessed, cornerRadius: 10)

                            Text("Icon Symbol")
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(palette.inkSecondary)
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 6) {
                                    HardwareKeycapButton(isActive: symbol.isEmpty, cornerRadius: 8) {
                                        symbol = ""
                                    } label: {
                                        Text("None")
                                            .font(.footnote.weight(.semibold))
                                            .foregroundStyle(symbol.isEmpty ? palette.energyBadgeInk : palette.inkSecondary)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 7)
                                    }
                                    ForEach(Self.symbolChoices, id: \.self) { candidate in
                                        let chosen = symbol == candidate
                                        HardwareKeycapButton(isActive: chosen, cornerRadius: 8) {
                                            symbol = candidate
                                        } label: {
                                            Image(systemName: candidate)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(chosen ? palette.energyBadgeInk : palette.inkPrimary)
                                                .frame(width: 36, height: 34)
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
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(!isModifier ? palette.energyBadgeInk : palette.inkPrimary)
                                        .frame(maxWidth: .infinity, minHeight: 38)
                                }
                                HardwareKeycapButton(isActive: isModifier, ramp: .warmTactile, cornerRadius: 8) {
                                    isModifier = true
                                } label: {
                                    Text("Hold Modifier")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(isModifier ? palette.tactileBadgeInk : palette.inkPrimary)
                                        .frame(maxWidth: .infinity, minHeight: 38)
                                }
                            }

                            HardwareDivider()

                            if isModifier {
                                ForEach(ExpressKeysStore.modifierChoices, id: \.mask.rawValue) { choice in
                                    let selected = modifierMaskRaw == choice.mask.rawValue
                                    HardwareKeycapButton(isActive: selected, ramp: .warmTactile, cornerRadius: 8) {
                                        modifierMaskRaw = choice.mask.rawValue
                                        if label.trimmingCharacters(in: .whitespaces).isEmpty {
                                            label = choice.title
                                        }
                                    } label: {
                                        HStack {
                                            if let sym = choice.symbol {
                                                Image(systemName: sym)
                                                    .font(.subheadline.weight(.semibold))
                                                    .foregroundStyle(selected ? palette.tactileBadgeInk : palette.inkSecondary)
                                            }
                                            Text(choice.title)
                                                .font(.subheadline.weight(.medium))
                                                .foregroundStyle(palette.inkPrimary)
                                            Spacer()
                                            if selected {
                                                Image(systemName: "checkmark")
                                                    .font(.footnote.weight(.bold))
                                                    .foregroundStyle(palette.tactileBadgeInk)
                                            }
                                        }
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
                            HardwareKeycapButton(accent: palette.statusDanger, cornerRadius: 10) {
                                onDelete()
                                dismiss()
                            } label: {
                                HStack {
                                    Spacer()
                                    Text("Delete Key")
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(palette.statusDanger)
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
                    .foregroundStyle(palette.energyBadgeInk)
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
    }
}
