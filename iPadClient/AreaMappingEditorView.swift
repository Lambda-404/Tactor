import SwiftUI
import VPadProtocol

private enum PreviewCornerHandle: CaseIterable {
    case topLeft, topRight, bottomLeft, bottomRight
}

struct AreaMappingEditorView: View {
    @ObservedObject var coordinator: SessionCoordinator
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var draftState: AreaMappingDraftState
    @State private var dragStartPortion: MappingRegion?
    @State private var dragStartScreenRegion: MappingRegion?
    @State private var highlightedCorner: PreviewCornerHandle?
    @State private var lastTestedPoint: MappingCornerPoint?
    @State private var didSendPreviewMapping = false

    private var palette: TactorPalette {
        TactorPalette.resolved(for: colorScheme, contrast: colorSchemeContrast)
    }

    init(coordinator: SessionCoordinator) {
        self.coordinator = coordinator
        _draftState = State(initialValue: AreaMappingDraftState(
            targetProfileBundleID: coordinator.activeProfile.bundleIdentifier,
            targetProfileName: coordinator.activeProfile.name,
            connectedMacName: coordinator.lastKnownPeerName,
            liveMapping: coordinator.activeAreaMapping,
            availableDisplays: coordinator.availableDisplays,
            fallbackDisplaySize: coordinator.hostDisplaySize
        ))
    }

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                let sideBySide = geo.size.width >= 740 && !dynamicTypeSize.isAccessibilitySize

                ZStack {
                    palette.canvasChassis.ignoresSafeArea()

                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            contextBanner

                            if let notice = draftState.externalNotice {
                                externalNoticeCard(notice)
                            }

                            if let validationError = draftState.validationError {
                                validationErrorCard(validationError)
                            }

                            if sideBySide {
                                HStack(alignment: .top, spacing: 16) {
                                    iPadActiveAreaPreview
                                        .frame(maxWidth: .infinity)
                                    macTargetAreaPreview
                                        .frame(maxWidth: .infinity)
                                }
                            } else {
                                VStack(spacing: 16) {
                                    iPadActiveAreaPreview
                                    macTargetAreaPreview
                                }
                            }

                            cornerVerificationCard

                            mappingControlsSection
                        }
                        .padding(20)
                    }
                }
            }
            .navigationTitle("Area Mapping")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        restorePreviewMappingIfNeeded()
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        commitAndDismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(draftState.validationError != nil)
                }
            }
        }
        .onChange(of: coordinator.activeAreaMapping) { _, _ in syncExternalState() }
        .onChange(of: coordinator.activeProfile) { _, _ in syncExternalState() }
        .onChange(of: coordinator.availableDisplays) { _, _ in syncExternalState() }
        .onChange(of: coordinator.lastKnownPeerName) { _, _ in syncExternalState() }
    }

    private func syncExternalState() {
        draftState.handleExternalSync(
            liveMapping: coordinator.activeAreaMapping,
            profileBundleID: coordinator.activeProfile.bundleIdentifier,
            profileName: coordinator.activeProfile.name,
            connectedMacName: coordinator.lastKnownPeerName,
            displays: coordinator.availableDisplays,
            fallbackDisplaySize: coordinator.hostDisplaySize
        )
    }

    private func commitAndDismiss() {
        guard let normalized = draftState.normalizedForCommit(canvasAspectRatio: coordinator.canvasAspectRatio) else {
            return
        }
        didSendPreviewMapping = false
        coordinator.commitAreaMappingDraft(
            normalized,
            targetProfileBundleID: draftState.targetProfileBundleID
        )
        dismiss()
    }

    private func restorePreviewMappingIfNeeded() {
        guard didSendPreviewMapping else { return }
        didSendPreviewMapping = false
        TCPFileClient.shared.sendAreaMappingUpdate(coordinator.activeAreaMapping)
    }

    private func sendCornerVerification(_ point: MappingCornerPoint) {
        guard coordinator.canAcceptRemoteInput else { return }
        let draft = draftState.normalizedForCommit(canvasAspectRatio: coordinator.canvasAspectRatio) ?? draftState.draft
        let bounds = draftState.resolvedTargetBounds(for: draft)
        let activeRect = draft.activeTabletRect(for: bounds)
        let pt = point.normalizedPoint(in: activeRect)

        TCPFileClient.shared.sendAreaMappingUpdate(draft)
        didSendPreviewMapping = true
        lastTestedPoint = point

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            UDPClient.shared.send(VPadPacket.stylusHover(
                x: Float32(pt.x),
                y: Float32(pt.y),
                tiltX: 0,
                tiltY: 0,
                rollAngle: 0,
                phase: .moved,
                modifiers: 0
            ))
        }
    }

    // MARK: - Context & Notices

    private var contextBanner: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Editing mapping for \(draftState.targetProfileName)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.inkPrimary)
                Text(draftState.connectedMacName.map { "Connected Mac: \($0)" } ?? "Changes apply when you tap Done.")
                    .font(.footnote)
                    .foregroundStyle(palette.inkSecondary)
            }
            Spacer()
            if draftState.hasLocalEdits {
                Button("Revert") {
                    draftState.reloadFromLive(
                        profileBundleID: coordinator.activeProfile.bundleIdentifier,
                        profileName: coordinator.activeProfile.name,
                        connectedMacName: coordinator.lastKnownPeerName
                    )
                    restorePreviewMappingIfNeeded()
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(palette.inkSecondary)
                .frame(minHeight: 36)
            }
            Button("Reset") {
                draftState.edit {
                    $0 = AreaMappingConfiguration(tabletAspectRatio: coordinator.canvasAspectRatio)
                }
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(palette.energyBadgeInk)
            .frame(minHeight: 36)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .tactorSurface(.raised, cornerRadius: 12)
    }

    private func externalNoticeCard(_ notice: ExternalMappingChangeNotice) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "info.circle.fill")
                    .foregroundStyle(palette.statusWarning)
                Text(notice.message)
                    .font(.subheadline)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 10) {
                if case .displayTopologyChanged = notice {
                    Button("Use Main Display") {
                        draftState.applyDisconnectedDisplayFallback()
                    }
                    .buttonStyle(HardwareKeycapStyle(isActive: true, cornerRadius: 10))
                } else {
                    Button("Reload live mapping") {
                        draftState.reloadFromLive(
                            profileBundleID: coordinator.activeProfile.bundleIdentifier,
                            profileName: coordinator.activeProfile.name,
                            connectedMacName: coordinator.lastKnownPeerName
                        )
                    }
                    .buttonStyle(HardwareKeycapStyle(cornerRadius: 10))
                }
            }
        }
        .padding(14)
        .tactorSurface(.elevated, cornerRadius: 14)
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(palette.statusWarning.opacity(0.6), lineWidth: 1)
                .allowsHitTesting(false)
        )
    }

    private func validationErrorCard(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(palette.statusDanger)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if draftState.draft.screenScope == .specificDisplay {
                Button("Use Main Display") {
                    draftState.applyDisconnectedDisplayFallback()
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(palette.energyBadgeInk)
            }
        }
        .padding(14)
        .tactorSurface(.elevated, cornerRadius: 14)
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(palette.statusDanger.opacity(0.6), lineWidth: 1)
                .allowsHitTesting(false)
        )
    }

    // MARK: - iPad Active Area Preview

    private var iPadActiveAreaPreview: some View {
        let draft = draftState.draft
        let portion = draft.tabletPortion ?? MappingRegion(x: 0, y: 0, width: 1, height: 1)
        let targetBounds = draftState.resolvedTargetBounds(for: draft)
        let effective = draft.activeTabletRect(for: targetBounds)
        let activePct = draft.effectiveAreaPercentage(for: targetBounds)
        let isCropped = draft.isAspectCropped(for: targetBounds)
        let activeColor = isCropped ? palette.intersectionCool : palette.energyMid
        let descriptionText = "\(activePct)% of mappable surface (\(draft.mappingMode == .forceProportions ? "Keep Aspect Ratio" : "Stretch to Fill"))."

        return HardwarePanelCard(title: "iPad Mappable Surface", badge: "\(activePct)% of surface") {
            GeometryReader { geo in
                let aspect = max(CGFloat(coordinator.canvasAspectRatio), 0.5)
                let maxW = max(geo.size.width - 20, 40)
                let maxH = max(geo.size.height - 20, 40)
                let frameW = min(maxW, maxH * aspect)
                let frameH = frameW / aspect
                let originX = (geo.size.width - frameW) / 2
                let originY = (geo.size.height - frameH) / 2

                let pRect = CGRect(
                    x: originX + CGFloat(portion.x) * frameW,
                    y: originY + CGFloat(portion.y) * frameH,
                    width: max(CGFloat(portion.width) * frameW, 14),
                    height: max(CGFloat(portion.height) * frameH, 14)
                )
                let eRect = CGRect(
                    x: originX + effective.minX * frameW,
                    y: originY + effective.minY * frameH,
                    width: max(effective.width * frameW, 10),
                    height: max(effective.height * frameH, 10)
                )

                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(palette.surfaceRecessed)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(palette.boundary, lineWidth: 1)
                        )
                        .frame(width: frameW, height: frameH)
                        .position(x: originX + frameW / 2, y: originY + frameH / 2)

                    // Requested tablet portion
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(palette.energyMid.opacity(0.65), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                        .frame(width: pRect.width, height: pRect.height)
                        .position(x: pRect.midX, y: pRect.midY)
                        .allowsHitTesting(false)

                    // Effective active aspect-matched or stretched region
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(activeColor.opacity(palette.isDark ? 0.24 : 0.14))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(activeColor, lineWidth: 2)
                        )
                        .overlay(
                            MappingPreviewCorners(labels: ("TL", "TR", "BL", "BR"), color: activeColor)
                        )
                        .overlay(alignment: .top) {
                            Text("Top ↑")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(activeColor)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(palette.surfaceElevated.opacity(0.92)))
                                .padding(.top, 3)
                        }
                        .frame(width: eRect.width, height: eRect.height)
                        .position(x: eRect.midX, y: eRect.midY)
                        .allowsHitTesting(false)

                    // Draggable body
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.clear)
                        .contentShape(Rectangle())
                        .frame(width: pRect.width, height: pRect.height)
                        .position(x: pRect.midX, y: pRect.midY)
                        .gesture(
                            DragGesture(minimumDistance: 1)
                                .onChanged { value in
                                    if dragStartPortion == nil {
                                        dragStartPortion = draftState.draft.tabletPortion ?? MappingRegion(x: 0, y: 0, width: 1, height: 1)
                                    }
                                    guard let start = dragStartPortion else { return }
                                    let dx = Double(value.translation.width / max(frameW, 1))
                                    let dy = Double(value.translation.height / max(frameH, 1))
                                    let nx = min(max(start.x + dx, 0.0), 1.0 - start.width)
                                    let ny = min(max(start.y + dy, 0.0), 1.0 - start.height)
                                    draftState.edit {
                                        $0.tabletPortion = MappingRegion(x: nx, y: ny, width: start.width, height: start.height)
                                    }
                                }
                                .onEnded { _ in
                                    dragStartPortion = nil
                                }
                        )

                    // Distinct drag handles
                    ForEach(PreviewCornerHandle.allCases, id: \.self) { handle in
                        let pt = cornerPoint(for: handle, in: pRect)
                        let isHighlighted = highlightedCorner == handle
                        Circle()
                            .fill(isHighlighted ? palette.tactileMid : palette.surfaceElevated)
                            .overlay(Circle().stroke(isHighlighted ? palette.tactileTip : palette.energyMid, lineWidth: 2.5))
                            .frame(width: 20, height: 20)
                            .contentShape(Circle().scale(1.6))
                            .position(pt)
                            .gesture(
                                DragGesture(minimumDistance: 1)
                                    .onChanged { value in
                                        highlightedCorner = handle
                                        if dragStartPortion == nil {
                                            dragStartPortion = draftState.draft.tabletPortion ?? MappingRegion(x: 0, y: 0, width: 1, height: 1)
                                        }
                                        guard let start = dragStartPortion else { return }
                                        let dx = Double(value.translation.width / max(frameW, 1))
                                        let dy = Double(value.translation.height / max(frameH, 1))
                                        let resized = resizePortion(start: start, handle: handle, dx: dx, dy: dy)
                                        draftState.edit {
                                            $0.tabletPortion = resized
                                        }
                                    }
                                    .onEnded { _ in
                                        dragStartPortion = nil
                                        highlightedCorner = nil
                                    }
                            )
                    }
                }
            }
            .frame(height: 196)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("iPad Mappable Surface")
            .accessibilityValue(descriptionText)

            Text(descriptionText)
                .font(.footnote)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Mac Target Area Preview

    private var macTargetAreaPreview: some View {
        let draft = draftState.draft
        let targetBounds = draft.customRegion?.cgRect ?? draftState.resolvedTargetBounds(for: draft)
        let targetName = targetDescription(for: draft)
        let boundsSummary = "\(targetName) · \(Int(targetBounds.width.rounded())) × \(Int(targetBounds.height.rounded())) px"

        return HardwarePanelCard(title: "Mac Target Area", badge: targetName) {
            GeometryReader { geo in
                let displays = effectiveDisplaysForPreview()
                let union = displaysUnion(displays)
                let pad: CGFloat = 14
                let availW = max(geo.size.width - pad * 2, 20)
                let availH = max(geo.size.height - pad * 2, 20)
                let scale = min(availW / max(union.width, 1), availH / max(union.height, 1))
                let originX = (geo.size.width - union.width * scale) / 2
                let originY = (geo.size.height - union.height * scale) / 2

                let toPreview: (CGRect) -> CGRect = { cg in
                    CGRect(
                        x: originX + (cg.minX - union.minX) * scale,
                        y: originY + (cg.minY - union.minY) * scale,
                        width: max(cg.width * scale, 16),
                        height: max(cg.height * scale, 16)
                    )
                }

                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(palette.surfaceRecessed)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(palette.boundary, lineWidth: 1)
                        )

                    ForEach(displays) { display in
                        let rect = toPreview(display.frame.cgRect)
                        let isSelectedDisplay = (draft.screenScope == .allDisplays)
                            || (draft.screenScope == .mainDisplay && display.isMain)
                            || (draft.screenScope == .specificDisplay && draft.targetDisplayID == display.displayID)

                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(isSelectedDisplay ? palette.surfaceRaised : palette.surfaceElevated.opacity(0.6))
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .strokeBorder(isSelectedDisplay ? palette.boundaryStrong : palette.boundary, lineWidth: 1)
                            )
                            .overlay {
                                VStack(spacing: 2) {
                                    Text(display.name)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(palette.inkPrimary)
                                        .lineLimit(1)
                                    Text("\(Int(display.frame.width))×\(Int(display.frame.height))")
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(palette.inkSecondary)
                                }
                                .padding(4)
                            }
                            .frame(width: rect.width, height: rect.height)
                            .position(x: rect.midX, y: rect.midY)
                            .onTapGesture {
                                draftState.edit {
                                    $0.screenScope = .specificDisplay
                                    $0.targetDisplayID = display.displayID
                                    $0.customRegion = nil
                                }
                            }
                    }

                    let activePreviewRect = toPreview(targetBounds)
                    if let custom = draft.customRegion {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(palette.energyMid.opacity(palette.isDark ? 0.24 : 0.15))
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .strokeBorder(palette.energyMid, lineWidth: 2)
                            )
                            .frame(width: activePreviewRect.width, height: activePreviewRect.height)
                            .position(x: activePreviewRect.midX, y: activePreviewRect.midY)
                            .gesture(
                                DragGesture(minimumDistance: 1)
                                    .onChanged { value in
                                        if dragStartScreenRegion == nil {
                                            dragStartScreenRegion = custom
                                        }
                                        guard let start = dragStartScreenRegion else { return }
                                        let dx = Double(value.translation.width / max(scale, 0.001))
                                        let dy = Double(value.translation.height / max(scale, 0.001))
                                        let nx = min(max(start.x + dx, Double(union.minX)), Double(union.maxX) - start.width)
                                        let ny = min(max(start.y + dy, Double(union.minY)), Double(union.maxY) - start.height)
                                        draftState.edit {
                                            $0.customRegion = MappingRegion(
                                                x: nx.rounded(),
                                                y: ny.rounded(),
                                                width: start.width,
                                                height: start.height
                                            )
                                        }
                                    }
                                    .onEnded { _ in
                                        dragStartScreenRegion = nil
                                    }
                            )

                        ForEach(PreviewCornerHandle.allCases, id: \.self) { handle in
                            let pt = cornerPoint(for: handle, in: activePreviewRect)
                            Circle()
                                .fill(palette.surfaceElevated)
                                .overlay(Circle().stroke(palette.energyMid, lineWidth: 2.5))
                                .frame(width: 20, height: 20)
                                .contentShape(Circle().scale(1.6))
                                .position(pt)
                                .gesture(
                                    DragGesture(minimumDistance: 1)
                                        .onChanged { value in
                                            if dragStartScreenRegion == nil {
                                                dragStartScreenRegion = custom
                                            }
                                            guard let start = dragStartScreenRegion else { return }
                                            let dx = Double(value.translation.width / max(scale, 0.001))
                                            let dy = Double(value.translation.height / max(scale, 0.001))
                                            let resized = resizeScreenRegion(start: start, handle: handle, dx: dx, dy: dy, bounds: union)
                                            draftState.edit {
                                                $0.customRegion = resized
                                            }
                                        }
                                        .onEnded { _ in
                                            dragStartScreenRegion = nil
                                        }
                                )
                        }
                    } else {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(palette.energyMid.opacity(palette.isDark ? 0.18 : 0.10))
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .strokeBorder(palette.energyMid, lineWidth: 2)
                            )
                            .overlay(
                                MappingPreviewCorners(
                                    labels: mappedCornerLabels(degrees: draft.effectiveOrientationDegrees),
                                    color: palette.energyTip
                                )
                            )
                            .frame(width: activePreviewRect.width, height: activePreviewRect.height)
                            .position(x: activePreviewRect.midX, y: activePreviewRect.midY)
                            .allowsHitTesting(false)
                    }

                    if let dragged = highlightedCorner {
                        let mappedHandle = rotatedHandle(dragged, degrees: draft.effectiveOrientationDegrees)
                        let mappedPt = cornerPoint(for: mappedHandle, in: activePreviewRect)
                        Circle()
                            .fill(palette.tactileMid)
                            .overlay(Circle().stroke(palette.tactileTip, lineWidth: 2))
                            .frame(width: 14, height: 14)
                            .position(mappedPt)
                            .allowsHitTesting(false)
                    }
                }
            }
            .frame(height: 196)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Mac Target Area")
            .accessibilityValue(boundsSummary)

            Text(boundsSummary)
                .font(.footnote)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var cornerVerificationCard: some View {
        HardwarePanelCard(
            title: "Test 4 Corners & Center",
            badge: coordinator.canAcceptRemoteInput ? "Pointer Only (No Click)" : "Connect Mac to Test"
        ) {
            HStack(spacing: 8) {
                ForEach(MappingCornerPoint.allCases) { point in
                    HardwareKeycapButton(
                        isActive: lastTestedPoint == point,
                        ramp: .warmTactile,
                        cornerRadius: 10
                    ) {
                        sendCornerVerification(point)
                    } label: {
                        Text(point.shortLabel)
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 38)
                    }
                    .disabled(!coordinator.canAcceptRemoteInput)
                    .accessibilityLabel("Move Mac cursor to \(point.accessibilityLabel)")
                }
            }

            if let tested = lastTestedPoint {
                Text("Moved Mac cursor to \(tested.accessibilityLabel) without clicking.")
                    .font(.caption)
                    .foregroundStyle(palette.inkSecondary)
            } else {
                Text("Moves the Mac cursor to each corner of your draft area without clicking your document.")
                    .font(.caption)
                    .foregroundStyle(palette.inkSecondary)
            }
        }
    }

    // MARK: - Controls

    private var mappingControlsSection: some View {
        let draft = draftState.draft
        let effectiveDegrees = draft.effectiveOrientationDegrees

        return VStack(spacing: 16) {
            HardwarePanelCard(title: "Aspect Ratio") {
                HStack(spacing: 8) {
                    fitModeButton(
                        title: "Keep Aspect Ratio",
                        subtitle: "Circles stay round; excess surface trims cleanly.",
                        isOval: false,
                        selected: draft.mappingMode == .forceProportions
                    ) {
                        draftState.edit { $0.mappingMode = .forceProportions }
                    }
                    fitModeButton(
                        title: "Stretch to Fill",
                        subtitle: "Uses full selected area; may stretch circles.",
                        isOval: true,
                        selected: draft.mappingMode == .fullArea
                    ) {
                        draftState.edit { $0.mappingMode = .fullArea }
                    }
                }
            }

            HardwarePanelCard(title: "Mac Display Target") {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        HardwareKeycapButton(
                            isActive: draft.screenScope == .mainDisplay && draft.customRegion == nil,
                            cornerRadius: 10
                        ) {
                            draftState.edit {
                                $0.screenScope = .mainDisplay
                                $0.targetDisplayID = nil
                                $0.customRegion = nil
                            }
                        } label: {
                            Text("Main Display")
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                        }

                        HardwareKeycapButton(
                            isActive: draft.screenScope == .allDisplays && draft.customRegion == nil,
                            cornerRadius: 10
                        ) {
                            draftState.edit {
                                $0.screenScope = .allDisplays
                                $0.targetDisplayID = nil
                                $0.customRegion = nil
                            }
                        } label: {
                            Text("All Displays")
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                        }

                        ForEach(draftState.availableDisplays) { display in
                            let selected = draft.screenScope == .specificDisplay
                                && draft.targetDisplayID == display.displayID
                                && draft.customRegion == nil
                            HardwareKeycapButton(isActive: selected, cornerRadius: 10) {
                                draftState.edit {
                                    $0.screenScope = .specificDisplay
                                    $0.targetDisplayID = display.displayID
                                    $0.customRegion = nil
                                }
                            } label: {
                                Text("\(display.name) (\(Int(display.frame.width))×\(Int(display.frame.height)))")
                                    .font(.subheadline.weight(.semibold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                            }
                        }
                    }
                }

                if draftState.availableDisplays.count <= 1 {
                    Text("Single display detected. Connect another Mac display to target Specific Display.")
                        .font(.caption)
                        .foregroundStyle(palette.inkMuted)
                }

                HardwareDivider()

                HardwareToggleRow(
                    title: "Custom Screen Region",
                    subtitle: "Restrict mapping to a sub-rectangle on the selected display.",
                    isOn: Binding(
                        get: { draft.customRegion != nil },
                        set: { enabled in
                            draftState.edit { cfg in
                                if enabled {
                                    let b = draftState.resolvedTargetBounds(for: cfg)
                                    cfg.customRegion = MappingRegion(
                                        x: (b.minX + b.width * 0.2).rounded(),
                                        y: (b.minY + b.height * 0.2).rounded(),
                                        width: (b.width * 0.6).rounded(),
                                        height: (b.height * 0.6).rounded()
                                    )
                                } else {
                                    cfg.customRegion = nil
                                }
                            }
                        }
                    )
                )

                if let custom = draft.customRegion {
                    let bounds = draftState.resolvedTargetBounds(for: draft)
                    HStack(spacing: 8) {
                        regionPresetButton("Center 60%") {
                            MappingRegion(
                                x: (bounds.minX + bounds.width * 0.2).rounded(),
                                y: (bounds.minY + bounds.height * 0.2).rounded(),
                                width: (bounds.width * 0.6).rounded(),
                                height: (bounds.height * 0.6).rounded()
                            )
                        }
                        regionPresetButton("Left Half") {
                            MappingRegion(
                                x: bounds.minX.rounded(),
                                y: bounds.minY.rounded(),
                                width: (bounds.width * 0.5).rounded(),
                                height: bounds.height.rounded()
                            )
                        }
                        regionPresetButton("Right Half") {
                            MappingRegion(
                                x: (bounds.minX + bounds.width * 0.5).rounded(),
                                y: bounds.minY.rounded(),
                                width: (bounds.width * 0.5).rounded(),
                                height: bounds.height.rounded()
                            )
                        }
                    }

                    numericRegionFields(region: custom, bounds: bounds)
                }
            }

            HardwarePanelCard(title: "iPad Working Area") {
                HStack(spacing: 8) {
                    ForEach([
                        ("Full (100%)", Optional<MappingRegion>.none),
                        ("Center 75% W×H", MappingRegion.centered(scale: 0.75)),
                        ("Bottom-Left 50%", MappingRegion(x: 0.0, y: 0.5, width: 0.5, height: 0.5)),
                        ("Bottom-Right 50%", MappingRegion(x: 0.5, y: 0.5, width: 0.5, height: 0.5))
                    ], id: \.0) { title, preset in
                        let selected = (preset == nil && draft.tabletPortion == nil) || (preset == draft.tabletPortion)
                        HardwareKeycapButton(isActive: selected, cornerRadius: 10) {
                            draftState.edit { $0.tabletPortion = preset }
                        } label: {
                            Text(title)
                                .font(.caption.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                        }
                    }
                }

                HStack(spacing: 8) {
                    HardwareKeycapButton(cornerRadius: 10) {
                        draftState.edit { cfg in
                            let current = cfg.tabletPortion ?? MappingRegion(x: 0, y: 0, width: 1, height: 1)
                            cfg.tabletPortion = MappingRegion(
                                x: max(0, (1.0 - current.width) / 2.0),
                                y: max(0, (1.0 - current.height) / 2.0),
                                width: current.width,
                                height: current.height
                            )
                        }
                    } label: {
                        Text("Re-center")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    }

                    HardwareKeycapButton(cornerRadius: 10) {
                        draftState.edit { cfg in
                            cfg.tabletPortion = nil
                            cfg.mappingMode = .forceProportions
                        }
                    } label: {
                        Text("Maximize (Keep Aspect)")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    }
                }

                let portion = draft.tabletPortion ?? MappingRegion(x: 0, y: 0, width: 1, height: 1)
                numericPortionFields(portion: portion)
            }

            HardwarePanelCard(title: "Input Orientation") {
                HStack(spacing: 8) {
                    ForEach([
                        (0, "0° Standard"),
                        (90, "90°"),
                        (180, "180° Left-Handed"),
                        (270, "270°")
                    ], id: \.0) { degrees, label in
                        let selected = effectiveDegrees == degrees
                        HardwareKeycapButton(isActive: selected, cornerRadius: 10) {
                            draftState.edit {
                                $0.isLeftHanded = false
                                $0.rotation = TabletRotation(rawValue: degrees) ?? .rotation0
                            }
                        } label: {
                            Text(label)
                                .font(.caption.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                        }
                    }
                }

                Text("Rotates pen coordinates only; ExpressKeys rail side is set in General Settings.")
                    .font(.caption)
                    .foregroundStyle(palette.inkMuted)
            }
        }
    }

    private func fitModeButton(
        title: String,
        subtitle: String,
        isOval: Bool,
        selected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        HardwareKeycapButton(isActive: selected, cornerRadius: 12, action: action) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .strokeBorder(palette.boundaryStrong, lineWidth: 1)
                        .frame(width: 34, height: 24)
                    Circle()
                        .stroke(selected ? palette.energyMid : palette.inkSecondary, lineWidth: 1.5)
                        .frame(width: 15, height: 15)
                        .scaleEffect(x: isOval ? 1.35 : 1.0, y: isOval ? 0.78 : 1.0)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(selected ? palette.energyBadgeInk : palette.inkPrimary)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(palette.inkSecondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
        }
    }

    private func regionPresetButton(_ title: String, builder: @escaping () -> MappingRegion) -> some View {
        HardwareKeycapButton(cornerRadius: 10) {
            draftState.edit { $0.customRegion = builder() }
        } label: {
            Text(title)
                .font(.caption.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
        }
    }

    private func numericRegionFields(region: MappingRegion, bounds: CGRect) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 12) {
                pixelStepper("X", value: region.x, range: Double(bounds.minX)...max(Double(bounds.maxX) - 20, Double(bounds.minX))) { next in
                    draftState.edit {
                        let width = $0.customRegion?.width ?? 20
                        $0.customRegion?.x = min(next, Double(bounds.maxX) - width)
                    }
                }
                pixelStepper("Y", value: region.y, range: Double(bounds.minY)...max(Double(bounds.maxY) - 20, Double(bounds.minY))) { next in
                    draftState.edit {
                        let height = $0.customRegion?.height ?? 20
                        $0.customRegion?.y = min(next, Double(bounds.maxY) - height)
                    }
                }
            }
            HStack(spacing: 12) {
                pixelStepper("Width", value: region.width, range: 20...max(Double(bounds.width), 20)) { next in
                    draftState.edit { $0.customRegion?.width = next }
                }
                pixelStepper("Height", value: region.height, range: 20...max(Double(bounds.height), 20)) { next in
                    draftState.edit { $0.customRegion?.height = next }
                }
            }
        }
    }

    private func pixelStepper(
        _ label: String,
        value: Double,
        range: ClosedRange<Double>,
        onChange: @escaping (Double) -> Void
    ) -> some View {
        Stepper(
            value: Binding(
                get: { min(max(value, range.lowerBound), range.upperBound) },
                set: { onChange($0) }
            ),
            in: range,
            step: 20
        ) {
            HStack {
                Text(label)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(palette.inkSecondary)
                Spacer()
                Text("\(Int(value.rounded())) px")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(palette.inkPrimary)
            }
        }
        .padding(8)
        .tactorSurface(.recessed, cornerRadius: 8)
    }

    private func numericPortionFields(portion: MappingRegion) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 12) {
                percentStepper("Left", value: portion.x, maxPercent: Int(((1.0 - portion.width) * 100).rounded())) { next in
                    draftState.edit {
                        let current = $0.tabletPortion ?? MappingRegion(x: 0, y: 0, width: 1, height: 1)
                        $0.tabletPortion = MappingRegion(x: next, y: current.y, width: current.width, height: current.height)
                    }
                }
                percentStepper("Top", value: portion.y, maxPercent: Int(((1.0 - portion.height) * 100).rounded())) { next in
                    draftState.edit {
                        let current = $0.tabletPortion ?? MappingRegion(x: 0, y: 0, width: 1, height: 1)
                        $0.tabletPortion = MappingRegion(x: current.x, y: next, width: current.width, height: current.height)
                    }
                }
            }
            HStack(spacing: 12) {
                percentStepper("Width", value: portion.width, minPercent: 20, maxPercent: Int(((1.0 - portion.x) * 100).rounded())) { next in
                    draftState.edit {
                        let current = $0.tabletPortion ?? MappingRegion(x: 0, y: 0, width: 1, height: 1)
                        $0.tabletPortion = MappingRegion(x: current.x, y: current.y, width: next, height: current.height)
                    }
                }
                percentStepper("Height", value: portion.height, minPercent: 20, maxPercent: Int(((1.0 - portion.y) * 100).rounded())) { next in
                    draftState.edit {
                        let current = $0.tabletPortion ?? MappingRegion(x: 0, y: 0, width: 1, height: 1)
                        $0.tabletPortion = MappingRegion(x: current.x, y: current.y, width: current.width, height: next)
                    }
                }
            }
        }
    }

    private func percentStepper(
        _ label: String,
        value: Double,
        minPercent: Int = 0,
        maxPercent: Int,
        onChange: @escaping (Double) -> Void
    ) -> some View {
        let upper = max(maxPercent, minPercent)
        let pct = min(max(Int((value * 100).rounded()), minPercent), upper)
        return Stepper(
            value: Binding(
                get: { pct },
                set: { onChange(Double($0) / 100.0) }
            ),
            in: minPercent...upper,
            step: 5
        ) {
            HStack {
                Text(label)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(palette.inkSecondary)
                Spacer()
                Text("\(pct)%")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(palette.inkPrimary)
            }
        }
        .padding(8)
        .tactorSurface(.recessed, cornerRadius: 8)
    }

    // MARK: - Geometry Helpers

    private func effectiveDisplaysForPreview() -> [DisplayDescriptor] {
        if !draftState.availableDisplays.isEmpty {
            return draftState.availableDisplays
        }
        return [
            DisplayDescriptor(
                displayID: 1,
                name: "Main Display",
                frame: MappingRegion(x: 0, y: 0, width: Double(draftState.fallbackDisplaySize.width), height: Double(draftState.fallbackDisplaySize.height)),
                isMain: true
            )
        ]
    }

    private func displaysUnion(_ displays: [DisplayDescriptor]) -> CGRect {
        var union = CGRect.null
        for d in displays {
            let rect = d.frame.cgRect
            if rect.width > 0 && rect.height > 0 {
                union = union.isNull ? rect : union.union(rect)
            }
        }
        return union.isNull ? CGRect(x: 0, y: 0, width: 1920, height: 1080) : union
    }

    private func targetDescription(for mapping: AreaMappingConfiguration) -> String {
        if mapping.customRegion != nil {
            return "Custom Region"
        }
        switch mapping.screenScope {
        case .allDisplays:
            return "All Displays"
        case .mainDisplay:
            return "Main Display"
        case .specificDisplay:
            if let id = mapping.targetDisplayID,
               let match = draftState.availableDisplays.first(where: { $0.displayID == id }) {
                return match.name
            }
            return "Disconnected Display"
        }
    }

    private func cornerPoint(for handle: PreviewCornerHandle, in rect: CGRect) -> CGPoint {
        switch handle {
        case .topLeft: return CGPoint(x: rect.minX, y: rect.minY)
        case .topRight: return CGPoint(x: rect.maxX, y: rect.minY)
        case .bottomLeft: return CGPoint(x: rect.minX, y: rect.maxY)
        case .bottomRight: return CGPoint(x: rect.maxX, y: rect.maxY)
        }
    }

    private func resizePortion(
        start: MappingRegion,
        handle: PreviewCornerHandle,
        dx: Double,
        dy: Double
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
        return MappingRegion(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    private func resizeScreenRegion(
        start: MappingRegion,
        handle: PreviewCornerHandle,
        dx: Double,
        dy: Double,
        bounds: CGRect
    ) -> MappingRegion {
        let minSize = 60.0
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
        return MappingRegion(
            x: minX.rounded(),
            y: minY.rounded(),
            width: (maxX - minX).rounded(),
            height: (maxY - minY).rounded()
        )
    }

    private func mappedCornerLabels(degrees: Int) -> (String, String, String, String) {
        switch degrees {
        case 90: return ("BL", "TL", "BR", "TR")
        case 180: return ("BR", "BL", "TR", "TL")
        case 270: return ("TR", "BR", "TL", "BL")
        default: return ("TL", "TR", "BL", "BR")
        }
    }

    private func rotatedHandle(_ handle: PreviewCornerHandle, degrees: Int) -> PreviewCornerHandle {
        switch degrees {
        case 90:
            switch handle {
            case .topLeft: return .topRight
            case .topRight: return .bottomRight
            case .bottomRight: return .bottomLeft
            case .bottomLeft: return .topLeft
            }
        case 180:
            switch handle {
            case .topLeft: return .bottomRight
            case .topRight: return .bottomLeft
            case .bottomLeft: return .topRight
            case .bottomRight: return .topLeft
            }
        case 270:
            switch handle {
            case .topLeft: return .bottomLeft
            case .bottomLeft: return .bottomRight
            case .bottomRight: return .topRight
            case .topRight: return .topLeft
            }
        default:
            return handle
        }
    }
}

private struct MappingPreviewCorners: View {
    let labels: (String, String, String, String)
    let color: Color

    var body: some View {
        VStack {
            HStack {
                marker(labels.0)
                Spacer()
                marker(labels.1)
            }
            Spacer()
            HStack {
                marker(labels.2)
                Spacer()
                marker(labels.3)
            }
        }
        .padding(4)
        .allowsHitTesting(false)
    }

    private func marker(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 8.5, weight: .bold).monospaced())
            .foregroundStyle(color)
    }
}
