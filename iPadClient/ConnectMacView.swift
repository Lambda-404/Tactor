import SwiftUI
import VPadProtocol

struct ConnectMacView: View {
    @ObservedObject var coordinator: SessionCoordinator
    let onScanPairingCode: () -> Void
    let onOpenConnectionOptions: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showCompanionHelp = false

    private var palette: TactorPalette {
        TactorPalette.resolved(for: colorScheme, contrast: colorSchemeContrast)
    }

    var body: some View {
        let state = coordinator.presentationState

        ZStack {
            palette.canvasChassis.ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    Text("Tactor")
                        .font(.headline)
                        .foregroundStyle(palette.inkPrimary)
                    Spacer()
                    Button {
                        showCompanionHelp = true
                    } label: {
                        Label("Get Mac Companion", systemImage: "laptopcomputer.and.arrow.down")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(palette.inkSecondary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 24)
                .frame(height: 56)

                Spacer(minLength: 16)

                VStack(spacing: 22) {
                    VStack(spacing: 12) {
                        Image(systemName: headerSymbol(for: state.statusKind))
                            .font(.system(size: 38, weight: .medium))
                            .foregroundStyle(symbolColor(for: state.statusKind))
                            .accessibilityHidden(true)

                        Text(state.headline)
                            .font(.largeTitle.weight(.bold))
                            .foregroundStyle(palette.inkPrimary)
                            .multilineTextAlignment(.center)

                        Text(state.detail)
                            .font(.body)
                            .foregroundStyle(palette.inkSecondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if state.statusKind == .unpaired || state.statusKind == .pairingRequired {
                        macMenuBarCue
                    }

                    if state.statusKind == .connecting || state.statusKind == .reconnecting {
                        connectingStatusRow(state: state)
                    } else if let notice = coordinator.pairingNotice, !notice.isEmpty {
                        noticeRow(notice, isWarning: state.statusKind != .ready)
                    }

                    VStack(spacing: 12) {
                        if state.statusKind == .connecting {
                            Button {
                                onOpenConnectionOptions()
                            } label: {
                                Text("Other connection options")
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(palette.inkOnAccent)
                                    .frame(maxWidth: .infinity, minHeight: 50)
                                    .background(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .fill(palette.energyMid)
                                    )
                            }
                            .buttonStyle(.plain)

                            if coordinator.pendingPairingName != nil {
                                Button {
                                    coordinator.cancelPendingPairing()
                                } label: {
                                    Text("Cancel pairing")
                                        .font(.body.weight(.medium))
                                        .foregroundStyle(palette.inkPrimary)
                                        .frame(maxWidth: .infinity, minHeight: 44)
                                }
                                .buttonStyle(.plain)
                            }
                        } else if state.primaryAction == .retryConnection {
                            Button {
                                coordinator.retryConnection()
                            } label: {
                                Text("Retry")
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(palette.inkOnAccent)
                                    .frame(maxWidth: .infinity, minHeight: 50)
                                    .background(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .fill(palette.energyMid)
                                    )
                            }
                            .buttonStyle(.plain)

                            Button {
                                onScanPairingCode()
                            } label: {
                                Text("Scan pairing code")
                                    .font(.body.weight(.medium))
                                    .foregroundStyle(palette.energyBadgeInk)
                                    .frame(maxWidth: .infinity, minHeight: 44)
                            }
                            .buttonStyle(.plain)

                            Button {
                                onOpenConnectionOptions()
                            } label: {
                                Text("Other connection options")
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(palette.inkSecondary)
                                    .frame(maxWidth: .infinity, minHeight: 44)
                            }
                            .buttonStyle(.plain)
                        } else {
                            Button {
                                onScanPairingCode()
                            } label: {
                                Label("Scan pairing code", systemImage: "qrcode.viewfinder")
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(palette.inkOnAccent)
                                    .frame(maxWidth: .infinity, minHeight: 50)
                                    .background(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .fill(palette.energyMid)
                                    )
                            }
                            .buttonStyle(.plain)

                            Button {
                                coordinator.applyConnection(mode: .usb, host: "")
                            } label: {
                                Label(
                                    coordinator.usbCableDetected ? "Connect via USB Cable (Detected)" : "Use USB Cable",
                                    systemImage: "cable.connector"
                                )
                                .font(.body.weight(.medium))
                                .foregroundStyle(palette.inkPrimary)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(palette.surfaceElevated)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                                .strokeBorder(palette.boundary, lineWidth: 1)
                                        )
                                )
                            }
                            .buttonStyle(.plain)

                            Button {
                                onOpenConnectionOptions()
                            } label: {
                                Text("Other connection options")
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(palette.inkSecondary)
                                    .frame(maxWidth: .infinity, minHeight: 44)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .frame(maxWidth: 360)
                }
                .frame(maxWidth: 520)
                .padding(.horizontal, 28)

                Spacer(minLength: 24)
            }
        }
        .sheet(isPresented: $showCompanionHelp) {
            MacCompanionGuideSheet()
        }
        .animation(TactorMotion.resolve(TactorMotion.handoff, reduceMotion: reduceMotion), value: state.statusKind)
    }

    private var macMenuBarCue: some View {
        VStack(alignment: .trailing, spacing: 6) {
            HStack(spacing: 10) {
                Spacer()
                Image(systemName: "ipad.and.iphone")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.energyMid)
                Image(systemName: "wifi")
                    .font(.caption)
                    .foregroundStyle(palette.inkMuted)
                Text("Tue 9:41")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(palette.inkMuted)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(palette.surfaceElevated)
            )

            VStack(alignment: .leading, spacing: 4) {
                Text("Waiting for iPad")
                    .font(.caption2)
                    .foregroundStyle(palette.inkMuted)
                    .padding(.horizontal, 8)
                HStack(spacing: 6) {
                    Image(systemName: "qrcode")
                        .font(.caption2)
                    Text("Pair iPad…")
                        .font(.caption.weight(.semibold))
                }
                .foregroundStyle(palette.inkOnAccent)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(palette.energyMid)
                )
            }
            .padding(6)
            .frame(width: 170)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(palette.surfaceElevated)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(palette.boundaryStrong, lineWidth: 1)
                    )
            )
        }
        .frame(maxWidth: 320)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("On your Mac menu bar, click the Tactor icon and choose Pair iPad.")
    }

    private func connectingStatusRow(state: SessionPresentationState) -> some View {
        HStack(spacing: 10) {
            ProgressView()
                .tint(palette.energyMid)
            Text(state.headline)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(palette.inkPrimary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .tactorSurface(.raised, cornerRadius: 12)
    }

    private func noticeRow(_ message: String, isWarning: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: isWarning ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(isWarning ? palette.statusWarning : palette.statusSuccess)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .tactorSurface(.raised, cornerRadius: 12)
    }

    private func headerSymbol(for kind: SessionStatusKind) -> String {
        switch kind {
        case .unpaired, .pairingRequired:
            return "ipad.and.iphone"
        case .connecting, .reconnecting, .checkingPermissions:
            return "dot.radiowaves.left.and.right"
        case .hostBusy:
            return "person.2.slash"
        case .unsupportedVersion, .unreachable:
            return "exclamationmark.triangle"
        case .ready, .keyboardPaused, .accessibilityDenied, .permissionTimeout:
            return "laptopcomputer"
        }
    }

    private func symbolColor(for kind: SessionStatusKind) -> Color {
        switch kind {
        case .unpaired, .connecting, .reconnecting, .checkingPermissions:
            return palette.energyMid
        case .hostBusy, .pairingRequired, .unsupportedVersion, .unreachable, .accessibilityDenied, .permissionTimeout, .keyboardPaused:
            return palette.statusWarning
        case .ready:
            return palette.statusSuccess
        }
    }
}

private struct MacCompanionGuideSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    private var palette: TactorPalette {
        TactorPalette.resolved(for: colorScheme, contrast: colorSchemeContrast)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                palette.canvasChassis.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        HardwarePanelCard(title: "Install Tactor on Mac") {
                            Text("Tactor requires the lightweight Tactor companion app running in your Mac's menu bar (macOS 14.0 or later).")
                                .font(.body)
                                .foregroundStyle(palette.inkPrimary)
                            HardwareDivider()
                            Text("1. Install and launch Tactor on your Mac.")
                                .font(.subheadline)
                                .foregroundStyle(palette.inkSecondary)
                            Text("2. Click the iPad icon in the top-right macOS menu bar and choose Pair iPad…")
                                .font(.subheadline)
                                .foregroundStyle(palette.inkSecondary)
                            Text("3. Scan the QR code from this iPad, or connect directly with a USB-C cable.")
                                .font(.subheadline)
                                .foregroundStyle(palette.inkSecondary)
                        }
                    }
                    .padding(20)
                }
            }
            .navigationTitle("Mac Companion App")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }
}

struct ConnectionOptionsSheet: View {
    @ObservedObject var coordinator: SessionCoordinator
    let onScanPairingCode: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    @State private var selectedMode: TransportMode
    @State private var hostInput: String
    @State private var validationError: String?
    @State private var showDiagnostics = false

    init(coordinator: SessionCoordinator, onScanPairingCode: @escaping () -> Void) {
        self.coordinator = coordinator
        self.onScanPairingCode = onScanPairingCode
        _selectedMode = State(initialValue: coordinator.transportMode)
        _hostInput = State(initialValue: coordinator.manualHost)
    }

    private var palette: TactorPalette {
        TactorPalette.resolved(for: colorScheme, contrast: colorSchemeContrast)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                palette.canvasChassis.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        let state = coordinator.presentationState

                        if state.statusKind == .pairingRequired {
                            HardwarePanelCard(title: "Pairing Required") {
                                Text("This Mac requires pairing before accepting input.")
                                    .font(.subheadline)
                                    .foregroundStyle(palette.inkSecondary)
                                Button {
                                    dismiss()
                                    onScanPairingCode()
                                } label: {
                                    Label("Scan pairing code", systemImage: "qrcode.viewfinder")
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(palette.inkOnAccent)
                                        .frame(maxWidth: .infinity, minHeight: 44)
                                        .background(
                                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                .fill(palette.energyMid)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        HardwarePanelCard(title: "Pairing & Saved Mac") {
                            if let profile = PairingProfileStore.shared.profile {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(profile.name)
                                            .font(.body.weight(.semibold))
                                            .foregroundStyle(palette.inkPrimary)
                                        Text(state.statusKind == .ready ? state.detail : "Saved Mac pairing")
                                            .font(.caption)
                                            .foregroundStyle(palette.inkSecondary)
                                    }
                                    Spacer()
                                    Text(state.connectionBadge)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(palette.energyBadgeInk)
                                }
                            } else {
                                Text("On your Mac, open Tactor in the menu bar and choose Pair iPad.")
                                    .font(.subheadline)
                                    .foregroundStyle(palette.inkSecondary)
                            }
                            Button {
                                dismiss()
                                onScanPairingCode()
                            } label: {
                                Label(
                                    PairingProfileStore.shared.profile == nil ? "Scan pairing code" : "Pair a different Mac",
                                    systemImage: "qrcode.viewfinder"
                                )
                                .font(.body.weight(.semibold))
                                .foregroundStyle(palette.energyBadgeInk)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(palette.surfaceRaised)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                .strokeBorder(palette.boundaryStrong, lineWidth: 1)
                                        )
                                )
                            }
                            .buttonStyle(.plain)
                        }

                        HardwarePanelCard(title: "Connection Route") {
                            ForEach(TransportMode.allCases) { mode in
                                let isSelected = selectedMode == mode
                                Button {
                                    selectedMode = mode
                                    validationError = nil
                                } label: {
                                    HStack(alignment: .top, spacing: 12) {
                                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                            .font(.title3)
                                            .foregroundStyle(isSelected ? palette.energyMid : palette.inkSecondary)
                                            .padding(.top, 2)

                                        VStack(alignment: .leading, spacing: 3) {
                                            HStack(spacing: 8) {
                                                Text(mode.title)
                                                    .font(.body.weight(.semibold))
                                                    .foregroundStyle(palette.inkPrimary)
                                                if mode == .usb, let usbStageLabel {
                                                    Text(usbStageLabel)
                                                        .font(.caption2.weight(.semibold))
                                                        .foregroundStyle(palette.energyBadgeInk)
                                                        .padding(.horizontal, 6)
                                                        .padding(.vertical, 2)
                                                        .background(
                                                            Capsule(style: .continuous)
                                                                .fill(palette.energyMid.opacity(0.14))
                                                        )
                                                }
                                            }
                                            Text(mode.detail)
                                                .font(.subheadline)
                                                .foregroundStyle(palette.inkSecondary)
                                                .fixedSize(horizontal: false, vertical: true)
                                        }
                                        Spacer(minLength: 0)
                                    }
                                    .padding(12)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .fill(isSelected ? palette.energyMid.opacity(palette.isDark ? 0.14 : 0.08) : palette.surfaceRaised)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                    .strokeBorder(isSelected ? palette.energyMid : palette.boundary, lineWidth: isSelected ? 1.5 : 1)
                                            )
                                    )
                                }
                                .buttonStyle(.plain)
                            }

                            if selectedMode == .direct {
                                HardwareDivider()
                                VStack(alignment: .leading, spacing: 6) {
                                    Text("Mac IP Address")
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(palette.inkSecondary)
                                    TextField("e.g. 192.168.1.42", text: $hostInput)
                                        .font(.body.monospaced())
                                        .foregroundStyle(palette.inkPrimary)
                                        .textInputAutocapitalization(.never)
                                        .autocorrectionDisabled()
                                        .keyboardType(.numbersAndPunctuation)
                                        .padding(12)
                                        .tactorSurface(.recessed, cornerRadius: 10)
                                }
                            }

                            if let validationError {
                                Text(validationError)
                                    .font(.subheadline)
                                    .foregroundStyle(palette.statusDanger)
                            }

                            Button {
                                connectTapped()
                            } label: {
                                Text(coordinator.isConnected ? "Reconnect" : "Connect")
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

                        if coordinator.lastConnectionDiagnostic != nil || coordinator.remoteHost != nil || coordinator.isConnected {
                            HardwarePanelCard(title: "Diagnostics") {
                                DisclosureGroup("Show network diagnostics", isExpanded: $showDiagnostics) {
                                    VStack(alignment: .leading, spacing: 8) {
                                        diagnosticRow("State", value: state.headline)
                                        if let host = coordinator.remoteHost {
                                            diagnosticRow("Remote IP", value: host)
                                        }
                                        if let udp = coordinator.udpLatencyMilliseconds {
                                            diagnosticRow("UDP RTT", value: String(format: "%.1f ms", udp))
                                        }
                                        if let tcp = coordinator.latencyMilliseconds {
                                            diagnosticRow("TCP RTT", value: String(format: "%.1f ms", tcp))
                                        }
                                        diagnosticRow("Dropped Packets", value: "\(coordinator.droppedPackets)")
                                        if let diag = coordinator.lastConnectionDiagnostic {
                                            Text(diag)
                                                .font(.footnote.monospaced())
                                                .foregroundStyle(palette.inkSecondary)
                                        }
                                    }
                                    .padding(.top, 8)
                                }
                                .tint(palette.energyMid)
                            }
                        }
                    }
                    .padding(20)
                }
            }
            .navigationTitle("Connection Options")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }

    private func connectTapped() {
        let trimmed = hostInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if selectedMode == .direct {
            guard !trimmed.isEmpty else {
                validationError = "Enter your Mac's IP address before connecting."
                return
            }
            let allowed = CharacterSet(charactersIn: "0123456789.:abcdefABCDEF-")
            guard trimmed.unicodeScalars.allSatisfy({ allowed.contains($0) }) else {
                validationError = "Enter a valid IPv4 or IPv6 address."
                return
            }
        }
        validationError = nil
        coordinator.applyConnection(mode: selectedMode, host: trimmed)
        dismiss()
    }

    private var usbStageLabel: String? {
        if coordinator.isConnected && coordinator.activeTransportRoute == .usb {
            return "Active over USB"
        }
        if coordinator.usbCableDetected {
            return (coordinator.connectionState == .connecting || coordinator.connectionState == .handshaking)
                ? "Connecting via USB"
                : "Cable detected"
        }
        return nil
    }

    private func diagnosticRow(_ label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(palette.inkSecondary)
            Spacer()
            Text(value)
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(palette.inkPrimary)
        }
    }
}

struct AccessibilityStepsSheet: View {
    @ObservedObject var coordinator: SessionCoordinator
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    private var palette: TactorPalette {
        TactorPalette.resolved(for: colorScheme, contrast: colorSchemeContrast)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                palette.canvasChassis.ignoresSafeArea()

                ScrollView {
                    let state = coordinator.presentationState
                    let macName = state.deviceDisplayName == "Not connected" ? "your Mac" : state.deviceDisplayName
                    VStack(alignment: .leading, spacing: 16) {
                        HardwarePanelCard(title: "Permission Status") {
                            HStack(spacing: 10) {
                                Image(systemName: coordinator.isHostAccessibilityTrusted ? "checkmark.circle.fill" : "clock.badge.exclamationmark")
                                    .foregroundStyle(coordinator.isHostAccessibilityTrusted ? palette.statusSuccess : palette.statusWarning)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(coordinator.isHostAccessibilityTrusted ? "Confirmed on \(macName)" : "Waiting for \(macName) to confirm")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(palette.inkPrimary)
                                    Text("Tactor needs macOS Accessibility access so it can move the pointer and draw with Apple Pencil.")
                                        .font(.caption)
                                        .foregroundStyle(palette.inkSecondary)
                                }
                            }
                        }

                        HardwarePanelCard(title: "Allow Tactor to control \(macName)") {
                            stepRow(
                                number: 1,
                                text: "On \(macName), click the Tactor icon in the menu bar and choose Open Accessibility Settings."
                            )
                            HardwareDivider()
                            stepRow(
                                number: 2,
                                text: "In System Settings → Privacy & Security → Accessibility, turn on Tactor."
                            )
                            HardwareDivider()
                            stepRow(
                                number: 3,
                                text: "Keep this iPad nearby. Remote input activates automatically as soon as \(macName) reports permission is enabled."
                            )
                        }

                        Button {
                            coordinator.recheckHostPermissions()
                        } label: {
                            Text(coordinator.hostPermissionStatus == .checking ? "Checking \(macName)…" : "Check again")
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
                    .padding(20)
                }
            }
            .navigationTitle("Mac Permissions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .onChange(of: coordinator.hostPermissionStatus) { _, status in
                if status == .trusted {
                    dismiss()
                }
            }
        }
    }

    private func stepRow(number: Int, text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)")
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(palette.inkOnAccent)
                .frame(width: 26, height: 26)
                .background(Circle().fill(palette.energyMid))

            Text(text)
                .font(.body)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}
