import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI
import VPadProtocol

struct PairingView: View {
    private static let usbHostSentinel = "usb"

    private let isPreview: Bool

    @ObservedObject private var hostStatus = HostStatus.shared
    @State private var addresses: [String]
    @State private var selectedHost: String
    @State private var qrImage: NSImage?
    @State private var expiresAtDate: Date
    @State private var showConnectionDetails = false
    @State private var forceShowQRWhileConnected = false

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.dismiss) private var dismiss

    init() {
        self.isPreview = false
        _addresses = State(initialValue: [])
        _selectedHost = State(initialValue: "")
        _qrImage = State(initialValue: nil)
        _expiresAtDate = State(initialValue: .distantPast)
    }

    init(
        previewAddresses: [String],
        selectedHost: String,
        previewIdentity: IdentityKey = IdentityKey()
    ) {
        self.isPreview = true
        _addresses = State(initialValue: previewAddresses)
        _selectedHost = State(initialValue: selectedHost)
        if selectedHost.isEmpty {
            _qrImage = State(initialValue: nil)
            _expiresAtDate = State(initialValue: .distantPast)
        } else {
            let built = Self.buildQRCode(
                for: selectedHost,
                hostIdentity: previewIdentity,
                token: Data("preview-token".utf8),
                expiresAt: Date().timeIntervalSince1970 + 300
            )
            _qrImage = State(initialValue: built.image)
            _expiresAtDate = State(initialValue: built.expiresAt)
        }
    }

    private var palette: MacPalette {
        MacPalette.resolved(for: colorScheme, contrast: colorSchemeContrast)
    }

    var body: some View {
        ZStack {
            palette.canvasChassis.ignoresSafeArea()

            if !isPreview && hostStatus.isConnected && !forceShowQRWhileConnected {
                connectedConfirmationView
                    .padding(28)
            } else {
                qrPairingContent
            }
        }
        .frame(minWidth: 420, minHeight: 600)
        .onAppear {
            if !isPreview {
                load()
            }
        }
        .onChange(of: selectedHost) { _, _ in
            if !isPreview {
                rebuild()
            }
        }
    }

    private var connectedConfirmationView: some View {
        VStack(spacing: 18) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 44))
                .foregroundStyle(palette.statusSuccess)

            VStack(spacing: 6) {
                Text("Paired & Connected")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(palette.inkPrimary)

                Text("\(hostStatus.peerDescription ?? "iPad") is connected via \(hostStatus.activeRouteLabel ?? "Wi-Fi").")
                    .font(.subheadline)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
            }

            HStack(spacing: 10) {
                Button("Pair Another iPad") {
                    forceShowQRWhileConnected = true
                    load()
                }
                .buttonStyle(MacChipButtonStyle())

                Button("Done") {
                    dismiss()
                }
                .buttonStyle(MacPrimaryButtonStyle(cornerRadius: 10))
            }
        }
    }

    private var qrPairingContent: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            let remaining = Int(expiresAtDate.timeIntervalSince(timeline.date).rounded(.down))
            let isExpired = remaining <= 0

            VStack(spacing: 18) {
                VStack(spacing: 6) {
                    Text(Host.current().localizedName ?? "This Mac")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(palette.inkPrimary)

                    Text("On iPad, open Tactor and tap Scan pairing code.")
                        .font(.subheadline)
                        .foregroundStyle(palette.inkSecondary)
                        .multilineTextAlignment(.center)

                    MacStatusPill(
                        title: isExpired
                            ? "Code expired"
                            : String(format: "Expires in %d:%02d", remaining / 60, remaining % 60),
                        kind: isExpired ? .warning : .pending
                    )
                    .padding(.top, 2)
                }

                // High-contrast QR plate with generous intact quiet zone (#FFFFFF background).
                let qrPlateShape = RoundedRectangle(cornerRadius: 18, style: .continuous)
                ZStack {
                    if isExpired {
                        VStack(spacing: 12) {
                            Image(systemName: "qrcode")
                                .font(.system(size: 38, weight: .medium))
                                .foregroundStyle(palette.inkSecondary)
                            Text("Pairing code expired")
                                .font(.headline)
                                .foregroundStyle(palette.inkPrimary)
                            Text("Generate a fresh code before scanning.")
                                .font(.caption)
                                .foregroundStyle(palette.inkSecondary)
                            Button {
                                load()
                            } label: {
                                Label("Generate New Code", systemImage: "arrow.clockwise")
                            }
                            .buttonStyle(MacPrimaryButtonStyle(cornerRadius: 10))
                        }
                        .frame(width: 232, height: 232)
                    } else if let qrImage {
                        Image(nsImage: qrImage)
                            .interpolation(.none)
                            .resizable()
                            .frame(width: 232, height: 232)
                            .accessibilityLabel("Pairing QR code for \(Host.current().localizedName ?? "Mac")")
                    } else {
                        ProgressView()
                            .frame(width: 232, height: 232)
                    }
                }
                .padding(22)
                .background(
                    qrPlateShape
                        .fill(isExpired ? palette.surfaceElevated : Color.white)
                        .overlay(
                            qrPlateShape
                                .strokeBorder(
                                    isExpired ? palette.statusWarning.opacity(0.6) : palette.boundaryStrong,
                                    lineWidth: 1.5
                                )
                        )
                )

                if !addresses.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(addresses, id: \.self) { host in
                            Button(shortRouteChipLabel(host)) {
                                selectedHost = host
                            }
                            .buttonStyle(MacChipButtonStyle(isSelected: selectedHost == host))
                        }
                    }
                }

                if !isExpired {
                    Button {
                        load()
                    } label: {
                        Label("Refresh Pairing Code", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(MacChipButtonStyle())
                }

                MacStudioCard(cornerRadius: 12) {
                    DisclosureGroup("Connection Details", isExpanded: $showConnectionDetails) {
                        VStack(spacing: 6) {
                            telemetryLine(label: "Mac", value: Host.current().localizedName ?? "Mac")
                            telemetryLine(label: "Address", value: displayAddress(selectedHost), monospaced: true)
                            telemetryLine(label: "Ports", value: "TCP 8889 · UDP 8888", monospaced: true)
                        }
                        .padding(.top, 8)
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.inkSecondary)
                }
            }
            .padding(24)
        }
    }

    private func shortRouteChipLabel(_ host: String) -> String {
        if host == Self.usbHostSentinel {
            return "Use USB Cable"
        }
        if host.hasPrefix("169.254.") {
            return "USB Link-Local"
        }
        return "Wi-Fi"
    }

    private func telemetryLine(label: String, value: String, monospaced: Bool = false) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(palette.inkSecondary)
            Spacer()
            Text(value)
                .font(
                    monospaced
                        ? .system(size: 11.5, weight: .semibold, design: .monospaced)
                        : .system(size: 12, weight: .semibold)
                )
                .foregroundStyle(palette.inkPrimary)
        }
    }

    private func load() {
        addresses = Self.localIPv4Addresses()
        if !addresses.contains(selectedHost) {
            selectedHost = addresses.first ?? ""
        } else {
            rebuild()
        }
    }

    private func rebuild() {
        guard !selectedHost.isEmpty else {
            qrImage = nil
            expiresAtDate = .distantPast
            return
        }
        let built = Self.buildQRCode(for: selectedHost)
        expiresAtDate = built.expiresAt
        qrImage = built.image
    }

    private static func buildQRCode(for host: String) -> (image: NSImage?, expiresAt: Date) {
        let hostIdentity = HostIdentity.current()
        let (token, expiresAt) = PairingTokenManager.shared.generateToken(expiresIn: 300)
        return buildQRCode(
            for: host,
            hostIdentity: hostIdentity,
            token: token,
            expiresAt: expiresAt
        )
    }

    private static func buildQRCode(
        for host: String,
        hostIdentity: IdentityKey,
        token: Data,
        expiresAt: TimeInterval
    ) -> (image: NSImage?, expiresAt: Date) {
        let payload = PairingPayloadV2(
            version: 2,
            host: host,
            name: Host.current().localizedName ?? "Mac",
            tcpPort: VPadConstants.tcpPort,
            udpPort: VPadConstants.udpPort,
            hostIdentityPublicKey: hostIdentity.publicKeyData,
            pairingToken: token,
            expiresAt: expiresAt
        )
        let string = payload.encodeToURLString()
        return (makeQRCode(string), Date(timeIntervalSince1970: expiresAt))
    }

    private static func makeQRCode(_ string: String) -> NSImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        let context = CIContext()
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
    }

    private func displayAddress(_ host: String) -> String {
        if host == Self.usbHostSentinel {
            return "USB Cable (usbmuxd)"
        }
        return host.isEmpty ? "no address" : host
    }

    private func shortRouteLabel(_ host: String) -> String {
        if host == Self.usbHostSentinel {
            return "USB Cable"
        }
        if host.hasPrefix("169.254.") {
            return "USB Link-Local"
        }
        return "Wi-Fi · \(host)"
    }

    private static func localIPv4Addresses() -> [String] {
        var regular: [String] = []
        var linkLocal: [String] = []
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        if getifaddrs(&ifaddr) == 0, let first = ifaddr {
            defer { freeifaddrs(ifaddr) }

            var pointer: UnsafeMutablePointer<ifaddrs>? = first
            while let current = pointer {
                let interface = current.pointee
                if let address = interface.ifa_addr,
                   address.pointee.sa_family == UInt8(AF_INET) {
                    let name = String(cString: interface.ifa_name)
                    if name.hasPrefix("en") {
                        var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                        if getnameinfo(
                            address,
                            socklen_t(address.pointee.sa_len),
                            &host,
                            socklen_t(host.count),
                            nil,
                            0,
                            NI_NUMERICHOST
                        ) == 0 {
                            let bytes = host.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
                            let ip = String(decoding: bytes, as: UTF8.self)
                            if ip.hasPrefix("169.254.") {
                                linkLocal.append(ip)
                            } else if !ip.hasPrefix("127.") {
                                regular.append(ip)
                            }
                        }
                    }
                }
                pointer = interface.ifa_next
            }
        }

        var seen = Set<String>()
        var result: [String] = []
        for candidate in regular + linkLocal + [Self.usbHostSentinel] {
            if seen.insert(candidate).inserted {
                result.append(candidate)
            }
        }
        return result
    }
}
