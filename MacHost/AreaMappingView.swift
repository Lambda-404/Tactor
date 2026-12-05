import AppKit
import CoreGraphics
import SwiftUI
import VPadProtocol

/// Thread-safe cache of connected macOS display descriptors so background
/// network queues can populate `DisplayMetricsPayload` without hopping to main.
final class HostDisplayRegistry: @unchecked Sendable {
    static let shared = HostDisplayRegistry()

    private let lock = NSLock()
    private var cached: [DisplayDescriptor] = []

    private init() {}

    func update(_ descriptors: [DisplayDescriptor]) {
        lock.lock()
        cached = descriptors
        lock.unlock()
    }

    func snapshot() -> [DisplayDescriptor] {
        let current = lock.withLock { cached }
        if !current.isEmpty {
            return current
        }
        return Self.liveCGDescriptors()
    }

    static func liveCGDescriptors() -> [DisplayDescriptor] {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else {
            let mainID = CGMainDisplayID()
            let bounds = CGDisplayBounds(mainID)
            let rect = (bounds.width > 0 && bounds.height > 0)
                ? bounds
                : CGRect(x: 0, y: 0, width: 1920, height: 1080)
            return [DisplayDescriptor(
                displayID: mainID,
                name: "Main Display",
                frame: MappingRegion.from(cgRect: rect),
                isMain: true
            )]
        }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &ids, &count) == .success else { return [] }
        let mainID = CGMainDisplayID()
        return ids.prefix(Int(count)).enumerated().map { idx, id in
            let bounds = CGDisplayBounds(id)
            return DisplayDescriptor(
                displayID: id,
                name: id == mainID ? "Main Display" : "Display \(idx + 1)",
                frame: MappingRegion.from(cgRect: bounds),
                isMain: id == mainID
            )
        }
    }
}

@MainActor
final class AreaMappingViewModel: ObservableObject {
    static let shared = AreaMappingViewModel()
    private let userDefaultsKey = "vpad.areaMapping.config"

    private var isApplyingRemoteUpdate = false
    private var screenObserver: NSObjectProtocol?

    @Published var config: AreaMappingConfiguration {
        didSet {
            save()
            EventInjector.shared.areaMapping = config
            if !isApplyingRemoteUpdate {
                TCPServer.shared.broadcastDisplayMetrics(isUserOverrideFromMac: true)
            }
        }
    }

    struct ScreenInfo: Identifiable, Hashable {
        let id: UInt32
        let name: String
        let resolution: String
        let frame: CGRect
        let isMain: Bool
    }

    @Published var availableScreens: [ScreenInfo] = []

    init() {
        if let data = UserDefaults.standard.data(forKey: userDefaultsKey),
           let saved = try? JSONDecoder().decode(AreaMappingConfiguration.self, from: data) {
            self.config = saved
        } else {
            self.config = AreaMappingConfiguration()
        }
        refreshScreens()
        EventInjector.shared.areaMapping = config
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleScreenParametersChanged()
            }
        }
    }

    private func handleScreenParametersChanged() {
        refreshScreens()
        var updated = config
        var mutated = false

        if updated.screenScope == .specificDisplay {
            let stillConnected = availableScreens.contains { $0.id == updated.targetDisplayID }
            if !stillConnected {
                updated.screenScope = .mainDisplay
                updated.targetDisplayID = nil
                updated.customRegion = nil
                mutated = true
            }
        }

        if !mutated, let custom = updated.customRegion {
            let targetBounds = EventInjector.shared.resolvedTargetDisplayBounds(for: updated)
            if custom.cgRect.intersection(targetBounds).isEmpty || custom.width <= 0 || custom.height <= 0 {
                updated.customRegion = nil
                mutated = true
            }
        }

        if mutated {
            config = updated
        } else {
            TCPServer.shared.broadcastDisplayMetrics(isUserOverrideFromMac: false)
        }
    }

    func applyRemoteMapping(_ incoming: AreaMappingConfiguration) {
        isApplyingRemoteUpdate = true
        defer { isApplyingRemoteUpdate = false }

        var merged = config
        merged.mappingMode = incoming.mappingMode
        merged.screenScope = incoming.screenScope
        merged.rotation = incoming.rotation
        merged.isLeftHanded = incoming.isLeftHanded
        merged.tabletPortion = incoming.tabletPortion
        if incoming.tabletAspectRatio > 0 {
            merged.tabletAspectRatio = incoming.tabletAspectRatio
        }
        if incoming.screenScope == .specificDisplay {
            merged.targetDisplayID = incoming.targetDisplayID
        } else {
            merged.targetDisplayID = nil
        }
        merged.customRegion = incoming.customRegion
        config = merged
    }

    func refreshScreens() {
        let mainID = CGMainDisplayID()
        let screens = NSScreen.screens.enumerated().map { index, screen in
            let screenNumber = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? UInt32(index + 1)
            let name = screen.localizedName.isEmpty ? "Display \(index + 1)" : screen.localizedName
            let cgBounds = CGDisplayBounds(screenNumber)
            let frame = (cgBounds.width > 0 && cgBounds.height > 0) ? cgBounds : screen.frame
            let res = "\(Int(frame.width)) × \(Int(frame.height))"
            return ScreenInfo(
                id: screenNumber,
                name: name,
                resolution: res,
                frame: frame,
                isMain: screenNumber == mainID
            )
        }
        availableScreens = screens
        HostDisplayRegistry.shared.update(
            screens.map {
                DisplayDescriptor(
                    displayID: $0.id,
                    name: $0.name,
                    frame: MappingRegion.from(cgRect: $0.frame),
                    isMain: $0.isMain
                )
            }
        )
    }

    private func save() {
        if let data = try? JSONEncoder().encode(config) {
            UserDefaults.standard.set(data, forKey: userDefaultsKey)
        }
    }
}

private enum ScreenScopeMode: String, CaseIterable, Identifiable {
    case allDisplays
    case mainDisplay
    case specificDisplay
    case customRegion

    var id: String { rawValue }

    var title: String {
        switch self {
        case .allDisplays: return "All Displays"
        case .mainDisplay: return "Main Display"
        case .specificDisplay: return "Specific Display"
        case .customRegion: return "Custom Region"
        }
    }
}

private enum CornerHandle: CaseIterable {
    case topLeft, topRight, bottomLeft, bottomRight
}

struct AreaMappingView: View {
    static let windowID = "area-mapping"
    @StateObject private var viewModel = AreaMappingViewModel.shared

    // Local drag drafts so continuous mouse dragging does not flood TCP with metrics.
    @State private var draftCustomRegion: MappingRegion?
    @State private var dragStartCustomRegion: MappingRegion?
    @State private var draftTabletPortion: MappingRegion?
    @State private var dragStartTabletPortion: MappingRegion?

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                screenAreaSection
                tabletAreaSection
                controlsFooter
            }
            .padding(20)
        }
        .frame(minWidth: 640, minHeight: 700)
        .onAppear {
            viewModel.refreshScreens()
        }
    }

    // MARK: - Top Section: Mac Screen Area Interactive Canvas

    private var screenScopeMode: ScreenScopeMode {
        if viewModel.config.customRegion != nil {
            return .customRegion
        }
        switch viewModel.config.screenScope {
        case .allDisplays: return .allDisplays
        case .mainDisplay: return .mainDisplay
        case .specificDisplay: return .specificDisplay
        }
    }

    private var screenAreaSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Mac Screen Area")
                        .font(.headline)
                    Spacer()
                    Button {
                        ScreenRegionPickerOverlay.shared.beginSelection { cgRect, displayID in
                            guard let cgRect else { return }
                            if let displayID {
                                viewModel.config.screenScope = .specificDisplay
                                viewModel.config.targetDisplayID = displayID
                            } else {
                                viewModel.config.screenScope = .allDisplays
                                viewModel.config.targetDisplayID = nil
                            }
                            viewModel.config.customRegion = MappingRegion.from(cgRect: cgRect)
                        }
                    } label: {
                        Label("Select on Screen…", systemImage: "viewfinder")
                    }
                    .buttonStyle(.borderedProminent)
                }

                Picker("Screen Mode", selection: Binding(
                    get: { screenScopeMode },
                    set: { next in
                        switch next {
                        case .allDisplays:
                            viewModel.config.screenScope = .allDisplays
                            viewModel.config.targetDisplayID = nil
                            viewModel.config.customRegion = nil
                        case .mainDisplay:
                            viewModel.config.screenScope = .mainDisplay
                            viewModel.config.targetDisplayID = nil
                            viewModel.config.customRegion = nil
                        case .specificDisplay:
                            viewModel.config.screenScope = .specificDisplay
                            if viewModel.config.targetDisplayID == nil {
                                viewModel.config.targetDisplayID = viewModel.availableScreens.first?.id
                            }
                            viewModel.config.customRegion = nil
                        case .customRegion:
                            let bounds = currentTargetBounds()
                            let w = bounds.width * 0.6
                            let h = bounds.height * 0.6
                            viewModel.config.customRegion = MappingRegion(
                                x: Double(bounds.minX + (bounds.width - w) / 2.0),
                                y: Double(bounds.minY + (bounds.height - h) / 2.0),
                                width: Double(w),
                                height: Double(h)
                            )
                        }
                    }
                )) {
                    ForEach(ScreenScopeMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                if screenScopeMode == .specificDisplay, viewModel.availableScreens.count > 1 {
                    Picker("Target Display", selection: Binding(
                        get: { viewModel.config.targetDisplayID ?? viewModel.availableScreens.first?.id ?? 0 },
                        set: { nextID in
                            viewModel.config.screenScope = .specificDisplay
                            viewModel.config.targetDisplayID = nextID
                        }
                    )) {
                        ForEach(viewModel.availableScreens) { screen in
                            Text("\(screen.name) (\(screen.resolution))").tag(screen.id)
                        }
                    }
                }

                multiMonitorTopologyCanvas
                    .frame(height: 210)
            }
            .padding(6)
        }
    }

    private var multiMonitorTopologyCanvas: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(Color.secondary.opacity(0.28), lineWidth: 1)
                )

            GeometryReader { geo in
                let union = allDisplaysUnionBounds()
                let pad: CGFloat = 18
                let availW = max(geo.size.width - pad * 2, 10)
                let availH = max(geo.size.height - pad * 2, 10)
                let scale = min(availW / max(union.width, 1), availH / max(union.height, 1))
                let originX = (geo.size.width - union.width * scale) / 2.0
                let originY = (geo.size.height - union.height * scale) / 2.0

                let toCanvas: (CGRect) -> CGRect = { cg in
                    CGRect(
                        x: originX + (cg.minX - union.minX) * scale,
                        y: originY + (cg.minY - union.minY) * scale,
                        width: max(cg.width * scale, 12),
                        height: max(cg.height * scale, 12)
                    )
                }

                ZStack(alignment: .topLeading) {
                    // Render every physical screen in the topology
                    ForEach(viewModel.availableScreens) { screen in
                        let rect = toCanvas(screen.frame)
                        let isSelectedDisplay = (viewModel.config.screenScope == .specificDisplay && viewModel.config.targetDisplayID == screen.id)
                            || (viewModel.config.screenScope == .mainDisplay && screen.isMain)
                            || (viewModel.config.screenScope == .allDisplays)

                        ZStack {
                            RoundedRectangle(cornerRadius: 5)
                                .fill(Color.primary.opacity(isSelectedDisplay ? 0.11 : 0.05))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 5)
                                        .stroke(Color.primary.opacity(isSelectedDisplay ? 0.45 : 0.2), lineWidth: 1)
                                )
                            VStack(spacing: 2) {
                                Text(screen.name)
                                    .font(.caption2.weight(.semibold))
                                    .lineLimit(1)
                                Text(screen.resolution)
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            .padding(4)
                        }
                        .frame(width: rect.width, height: rect.height)
                        .position(x: rect.midX, y: rect.midY)
                        .onTapGesture {
                            viewModel.config.screenScope = .specificDisplay
                            viewModel.config.targetDisplayID = screen.id
                            if viewModel.config.customRegion != nil {
                                viewModel.config.customRegion = nil
                            }
                        }
                    }

                    // Active screen region overlay
                    let activeRegion = draftCustomRegion ?? viewModel.config.customRegion
                    let targetBounds = activeRegion?.cgRect ?? currentTargetBounds()
                    let targetCanvasRect = toCanvas(targetBounds)

                    if let region = activeRegion {
                        interactiveScreenBox(
                            canvasRect: targetCanvasRect,
                            region: region,
                            union: union,
                            scale: scale
                        )
                    } else {
                        RoundedRectangle(cornerRadius: 5)
                            .fill(Color.accentColor.opacity(0.16))
                            .overlay(
                                RoundedRectangle(cornerRadius: 5)
                                    .stroke(Color.accentColor, lineWidth: 2)
                            )
                            .frame(width: targetCanvasRect.width, height: targetCanvasRect.height)
                            .position(x: targetCanvasRect.midX, y: targetCanvasRect.midY)
                            .allowsHitTesting(false)
                    }
                }
            }
        }
    }

    private func interactiveScreenBox(
        canvasRect: CGRect,
        region: MappingRegion,
        union: CGRect,
        scale: CGFloat
    ) -> some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 4)
                .fill(Color.accentColor.opacity(0.22))
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(Color.accentColor, lineWidth: 2)
                )
                .overlay(alignment: .bottomLeading) {
                    Text("\(Int(region.width.rounded()))×\(Int(region.height.rounded()))")
                        .font(.caption2.monospacedDigit().weight(.semibold))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Color.black.opacity(0.65), in: RoundedRectangle(cornerRadius: 4))
                        .foregroundStyle(.white)
                        .padding(4)
                }
                .frame(width: canvasRect.width, height: canvasRect.height)
                .position(x: canvasRect.midX, y: canvasRect.midY)
                .gesture(
                    DragGesture(minimumDistance: 1)
                        .onChanged { value in
                            if dragStartCustomRegion == nil {
                                dragStartCustomRegion = viewModel.config.customRegion ?? region
                            }
                            guard let start = dragStartCustomRegion else { return }
                            let dx = Double(value.translation.width / max(scale, 0.001))
                            let dy = Double(value.translation.height / max(scale, 0.001))
                            let nextX = min(max(start.x + dx, Double(union.minX)), Double(union.maxX) - start.width)
                            let nextY = min(max(start.y + dy, Double(union.minY)), Double(union.maxY) - start.height)
                            draftCustomRegion = MappingRegion(x: nextX, y: nextY, width: start.width, height: start.height)
                        }
                        .onEnded { _ in
                            if let committed = draftCustomRegion {
                                viewModel.config.customRegion = committed
                            }
                            draftCustomRegion = nil
                            dragStartCustomRegion = nil
                        }
                )

            ForEach(CornerHandle.allCases, id: \.self) { handle in
                let pt = cornerPoint(for: handle, in: canvasRect)
                Circle()
                    .fill(Color.white)
                    .overlay(Circle().stroke(Color.accentColor, lineWidth: 2))
                    .frame(width: 11, height: 11)
                    .position(pt)
                    .gesture(
                        DragGesture(minimumDistance: 1)
                            .onChanged { value in
                                if dragStartCustomRegion == nil {
                                    dragStartCustomRegion = viewModel.config.customRegion ?? region
                                }
                                guard let start = dragStartCustomRegion else { return }
                                let dx = Double(value.translation.width / max(scale, 0.001))
                                let dy = Double(value.translation.height / max(scale, 0.001))
                                draftCustomRegion = resizeScreenRegion(
                                    start: start,
                                    handle: handle,
                                    dx: dx,
                                    dy: dy,
                                    bounds: union
                                )
                            }
                            .onEnded { _ in
                                if let committed = draftCustomRegion {
                                    viewModel.config.customRegion = committed
                                }
                                draftCustomRegion = nil
                                dragStartCustomRegion = nil
                            }
                    )
            }
        }
    }

    // MARK: - Bottom Section: iPad Tablet Area Interactive Canvas

    private var tabletAreaSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("iPad Tablet Area")
                        .font(.headline)
                    Spacer()
                    let portion = draftTabletPortion ?? viewModel.config.tabletPortion ?? MappingRegion(x: 0, y: 0, width: 1, height: 1)
                    Text("\(Int((portion.width * portion.height * 100).rounded()))% Canvas")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 8) {
                    Button("Full (100%)") {
                        viewModel.config.tabletPortion = nil
                    }
                    Button("Center 75%") {
                        viewModel.config.tabletPortion = MappingRegion.centered(scale: 0.75)
                    }
                    Button("BL 50%") {
                        viewModel.config.tabletPortion = MappingRegion(x: 0.0, y: 0.5, width: 0.5, height: 0.5)
                    }
                    Button("BR 50%") {
                        viewModel.config.tabletPortion = MappingRegion(x: 0.5, y: 0.5, width: 0.5, height: 0.5)
                    }
                    Spacer()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                tabletPortionInteractiveCanvas
                    .frame(height: 210)
            }
            .padding(6)
        }
    }

    private var tabletPortionInteractiveCanvas: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(Color.secondary.opacity(0.28), lineWidth: 1)
                )

            GeometryReader { geo in
                let tabletAspect = max(CGFloat(viewModel.config.tabletAspectRatio), 0.5)
                let maxW = max(geo.size.width - 36, 40)
                let maxH = max(geo.size.height - 28, 40)
                let frameW = min(maxW, maxH * tabletAspect)
                let frameH = frameW / tabletAspect
                let frameOriginX = (geo.size.width - frameW) / 2.0
                let frameOriginY = (geo.size.height - frameH) / 2.0

                let portion = draftTabletPortion ?? viewModel.config.tabletPortion ?? MappingRegion(x: 0, y: 0, width: 1, height: 1)
                let screenBounds = currentTargetBounds()
                let effectiveNorm = previewEffectiveRect(portion: portion, screenBounds: screenBounds)

                let portionCanvasRect = CGRect(
                    x: frameOriginX + CGFloat(portion.x) * frameW,
                    y: frameOriginY + CGFloat(portion.y) * frameH,
                    width: max(CGFloat(portion.width) * frameW, 12),
                    height: max(CGFloat(portion.height) * frameH, 12)
                )

                let effectiveCanvasRect = CGRect(
                    x: frameOriginX + effectiveNorm.minX * frameW,
                    y: frameOriginY + effectiveNorm.minY * frameH,
                    width: max(effectiveNorm.width * frameW, 8),
                    height: max(effectiveNorm.height * frameH, 8)
                )

                ZStack(alignment: .topLeading) {
                    // Full iPad surface + diagonal hatch deadzone
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color.primary.opacity(0.06))
                        .overlay {
                            DiagonalHatchView()
                                .opacity(0.25)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                        }
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(Color.primary.opacity(0.25), lineWidth: 1.5)
                        )
                        .frame(width: frameW, height: frameH)
                        .position(x: frameOriginX + frameW / 2.0, y: frameOriginY + frameH / 2.0)

                    // Active 1:1 surface inside portion (may differ from portion if Force Proportions crops deadzone)
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.accentColor.opacity(0.25))
                        .overlay(
                            RoundedRectangle(cornerRadius: 4)
                                .stroke(Color.accentColor, lineWidth: 2)
                        )
                        .frame(width: effectiveCanvasRect.width, height: effectiveCanvasRect.height)
                        .position(x: effectiveCanvasRect.midX, y: effectiveCanvasRect.midY)
                        .allowsHitTesting(false)

                    // Interactive portion drag & corner handles
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.clear)
                        .overlay(
                            RoundedRectangle(cornerRadius: 4)
                                .stroke(Color.white.opacity(0.55), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                        )
                        .contentShape(Rectangle())
                        .frame(width: portionCanvasRect.width, height: portionCanvasRect.height)
                        .position(x: portionCanvasRect.midX, y: portionCanvasRect.midY)
                        .gesture(
                            DragGesture(minimumDistance: 1)
                                .onChanged { value in
                                    if dragStartTabletPortion == nil {
                                        dragStartTabletPortion = viewModel.config.tabletPortion ?? MappingRegion(x: 0, y: 0, width: 1, height: 1)
                                    }
                                    guard let start = dragStartTabletPortion else { return }
                                    let dx = Double(value.translation.width / max(frameW, 1))
                                    let dy = Double(value.translation.height / max(frameH, 1))
                                    let nextX = min(max(start.x + dx, 0.0), 1.0 - start.width)
                                    let nextY = min(max(start.y + dy, 0.0), 1.0 - start.height)
                                    draftTabletPortion = MappingRegion(x: nextX, y: nextY, width: start.width, height: start.height)
                                }
                                .onEnded { _ in
                                    commitTabletPortion()
                                }
                        )

                    ForEach(CornerHandle.allCases, id: \.self) { handle in
                        let pt = cornerPoint(for: handle, in: portionCanvasRect)
                        Circle()
                            .fill(Color.white)
                            .overlay(Circle().stroke(Color.accentColor, lineWidth: 2))
                            .frame(width: 11, height: 11)
                            .position(pt)
                            .gesture(
                                DragGesture(minimumDistance: 1)
                                    .onChanged { value in
                                        if dragStartTabletPortion == nil {
                                            dragStartTabletPortion = viewModel.config.tabletPortion ?? MappingRegion(x: 0, y: 0, width: 1, height: 1)
                                        }
                                        guard let start = dragStartTabletPortion else { return }
                                        let dx = Double(value.translation.width / max(frameW, 1))
                                        let dy = Double(value.translation.height / max(frameH, 1))
                                        draftTabletPortion = resizeTabletPortion(
                                            start: start,
                                            handle: handle,
                                            dx: dx,
                                            dy: dy,
                                            screenBounds: screenBounds
                                        )
                                    }
                                    .onEnded { _ in
                                        commitTabletPortion()
                                    }
                            )
                    }
                }
            }
        }
    }

    private func previewEffectiveRect(portion: MappingRegion, screenBounds: CGRect) -> CGRect {
        var previewConfig = viewModel.config
        previewConfig.tabletPortion = portion
        return previewConfig.activeTabletRect(for: screenBounds)
    }

    private func commitTabletPortion() {
        if let committed = draftTabletPortion {
            if committed.width >= 0.99 && committed.height >= 0.99 {
                viewModel.config.tabletPortion = nil
            } else {
                viewModel.config.tabletPortion = committed
            }
        }
        draftTabletPortion = nil
        dragStartTabletPortion = nil
    }

    // MARK: - Controls Footer

    private var controlsFooter: some View {
        GroupBox {
            VStack(spacing: 10) {
                HStack(spacing: 16) {
                    Toggle("Force Proportions (1:1)", isOn: Binding(
                        get: { viewModel.config.mappingMode == .forceProportions },
                        set: { viewModel.config.mappingMode = $0 ? .forceProportions : .fullArea }
                    ))
                    Toggle("Left-Handed 180°", isOn: $viewModel.config.isLeftHanded)
                    Spacer()
                }

                HStack {
                    Text("Orientation")
                        .font(.subheadline)
                    Picker("Orientation", selection: $viewModel.config.rotation) {
                        Text("0°").tag(TabletRotation.rotation0)
                        Text("90°").tag(TabletRotation.rotation90)
                        Text("180°").tag(TabletRotation.rotation180)
                        Text("270°").tag(TabletRotation.rotation270)
                    }
                    .pickerStyle(.segmented)

                    Spacer(minLength: 16)

                    Button("Reset Defaults") {
                        viewModel.config = AreaMappingConfiguration()
                    }
                }
            }
            .padding(6)
        }
    }

    // MARK: - Geometry Helpers

    private func allDisplaysUnionBounds() -> CGRect {
        var union = CGRect.null
        for screen in viewModel.availableScreens {
            union = union.isNull ? screen.frame : union.union(screen.frame)
        }
        return union.isNull ? EventInjector.defaultAllDisplaysBounds() : union
    }

    private func currentTargetBounds() -> CGRect {
        EventInjector.shared.resolvedTargetDisplayBounds(for: viewModel.config)
    }

    private func cornerPoint(for handle: CornerHandle, in rect: CGRect) -> CGPoint {
        switch handle {
        case .topLeft: return CGPoint(x: rect.minX, y: rect.minY)
        case .topRight: return CGPoint(x: rect.maxX, y: rect.minY)
        case .bottomLeft: return CGPoint(x: rect.minX, y: rect.maxY)
        case .bottomRight: return CGPoint(x: rect.maxX, y: rect.maxY)
        }
    }

    private func resizeScreenRegion(
        start: MappingRegion,
        handle: CornerHandle,
        dx: Double,
        dy: Double,
        bounds: CGRect
    ) -> MappingRegion {
        let minSize = 100.0
        var minX = start.x
        var minY = start.y
        var maxX = start.x + start.width
        var maxY = start.y + start.height

        switch handle {
        case .topLeft:
            minX = min(max(start.x + dx, Double(bounds.minX)), maxX - minSize)
            minY = min(max(start.y + dy, Double(bounds.minY)), maxY - minSize)
        case .topRight:
            maxX = max(min(start.x + start.width + dx, Double(bounds.maxX)), minX + minSize)
            minY = min(max(start.y + dy, Double(bounds.minY)), maxY - minSize)
        case .bottomLeft:
            minX = min(max(start.x + dx, Double(bounds.minX)), maxX - minSize)
            maxY = max(min(start.y + start.height + dy, Double(bounds.maxY)), minY + minSize)
        case .bottomRight:
            maxX = max(min(start.x + start.width + dx, Double(bounds.maxX)), minX + minSize)
            maxY = max(min(start.y + start.height + dy, Double(bounds.maxY)), minY + minSize)
        }
        return MappingRegion(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    private func resizeTabletPortion(
        start: MappingRegion,
        handle: CornerHandle,
        dx: Double,
        dy: Double,
        screenBounds: CGRect
    ) -> MappingRegion {
        let minNorm = 0.20
        var minX = start.x
        var minY = start.y
        var maxX = start.x + start.width
        var maxY = start.y + start.height

        switch handle {
        case .topLeft:
            minX = min(max(start.x + dx, 0.0), maxX - minNorm)
            minY = min(max(start.y + dy, 0.0), maxY - minNorm)
        case .topRight:
            maxX = max(min(start.x + start.width + dx, 1.0), minX + minNorm)
            minY = min(max(start.y + dy, 0.0), maxY - minNorm)
        case .bottomLeft:
            minX = min(max(start.x + dx, 0.0), maxX - minNorm)
            maxY = max(min(start.y + start.height + dy, 1.0), minY + minNorm)
        case .bottomRight:
            maxX = max(min(start.x + start.width + dx, 1.0), minX + minNorm)
            maxY = max(min(start.y + start.height + dy, 1.0), minY + minNorm)
        }

        var width = maxX - minX
        var height = maxY - minY

        if viewModel.config.mappingMode == .forceProportions,
           screenBounds.width > 0, screenBounds.height > 0 {
            let screenAspect = Double(screenBounds.width / screenBounds.height)
            let rot = viewModel.config.rotation.rawValue
            let quarterTurn = (rot == 90 || rot == 270)
            let targetScreenAspect = quarterTurn ? (1.0 / screenAspect) : screenAspect
            let tabletAspect = max(viewModel.config.tabletAspectRatio, 0.1)
            // Desired normalized ratio: (width * tabletAspect) / height == targetScreenAspect
            let desiredNormRatio = targetScreenAspect / tabletAspect
            height = min(max(width / desiredNormRatio, minNorm), 1.0)
            if width / height != desiredNormRatio {
                width = min(max(height * desiredNormRatio, minNorm), 1.0)
            }
            switch handle {
            case .topLeft:
                minX = max(0.0, maxX - width)
                minY = max(0.0, maxY - height)
            case .topRight:
                minY = max(0.0, maxY - height)
            case .bottomLeft:
                minX = max(0.0, maxX - width)
            case .bottomRight:
                break
            }
        }

        return MappingRegion(x: minX, y: minY, width: width, height: height)
    }
}

private struct DiagonalHatchView: View {
    var body: some View {
        Canvas { context, size in
            let step: CGFloat = 10
            var path = Path()
            var x = -size.height
            while x < size.width + size.height {
                path.move(to: CGPoint(x: x, y: 0))
                path.addLine(to: CGPoint(x: x + size.height, y: size.height))
                x += step
            }
            context.stroke(path, with: .color(.secondary.opacity(0.6)), lineWidth: 1)
        }
    }
}
