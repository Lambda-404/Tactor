import AVFoundation
import SwiftUI
import UIKit

struct QRScannerView: View {
    let onValidatedProfile: (PairedProfile) -> Void
    var onChooseOtherOptions: (() -> Void)? = nil
    var onCancel: (() -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var scannerState: ScannerState = .preparing
    @State private var rearmToken: Int = 0

    private enum ScannerState: Equatable {
        case preparing
        case scanning
        case invalidCode(String)
        case expiredCode(String)
        case cameraDenied
        case cameraUnavailable
    }

    // Keep camera overlays anchored in the dark studio palette so contrast remains
    // guaranteed over any bright or dark live video feed.
    private var overlayPalette: TactorPalette {
        TactorPalette.dark(highContrast: colorSchemeContrast == .increased)
    }

    var body: some View {
        ZStack {
            overlayPalette.canvasChassis.ignoresSafeArea()

            CameraScanner(
                rearmToken: rearmToken,
                onReady: {
                    if scannerState == .preparing {
                        scannerState = .scanning
                    }
                },
                onCode: { code in
                    handleDetectedCode(code)
                },
                onError: { failure in
                    switch failure {
                    case .denied:
                        scannerState = .cameraDenied
                    case .unavailable:
                        scannerState = .cameraUnavailable
                    }
                }
            )
            .ignoresSafeArea()

            if scannerState == .scanning || scannerState == .preparing {
                reticleOverlay
                    .allowsHitTesting(false)
            }

            VStack(spacing: 16) {
                topBar

                Spacer()

                bottomStatusCard
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 28)
        }
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            Text("Scan pairing code")
                .font(.headline)
                .foregroundStyle(overlayPalette.inkPrimary)

            Spacer()

            Button("Cancel") {
                onCancel?()
                dismiss()
            }
            .font(.body.weight(.semibold))
            .foregroundStyle(overlayPalette.inkPrimary)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(
                Capsule(style: .continuous)
                    .fill(overlayPalette.surfaceRaised)
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(overlayPalette.boundaryStrong, lineWidth: 1)
                    )
            )
            .buttonStyle(.plain)
            .accessibilityLabel("Cancel scanning")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(
            Capsule(style: .continuous)
                .fill(overlayPalette.surfaceElevated.opacity(0.94))
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(overlayPalette.boundaryStrong, lineWidth: 1)
                )
        )
    }

    @ViewBuilder
    private var bottomStatusCard: some View {
        switch scannerState {
        case .preparing:
            HStack(spacing: 10) {
                ProgressView()
                    .tint(overlayPalette.energyMid)
                Text("Starting camera…")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(overlayPalette.inkPrimary)
                if let onChooseOtherOptions {
                    Button("Other options") {
                        dismiss()
                        onChooseOtherOptions()
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(overlayPalette.energyMid)
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(
                Capsule(style: .continuous)
                    .fill(overlayPalette.surfaceElevated.opacity(0.95))
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(overlayPalette.boundaryStrong, lineWidth: 1)
                    )
            )

        case .scanning:
            HStack(spacing: 10) {
                Circle()
                    .fill(overlayPalette.energyMid)
                    .frame(width: 8, height: 8)
                Text("Point your iPad camera at the pairing code on your Mac.")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(overlayPalette.inkPrimary)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(
                Capsule(style: .continuous)
                    .fill(overlayPalette.surfaceElevated.opacity(0.95))
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(overlayPalette.boundaryStrong, lineWidth: 1)
                    )
            )

        case .invalidCode(let message), .expiredCode(let message):
            VStack(spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(overlayPalette.statusWarning)
                    Text(message)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(overlayPalette.inkPrimary)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }

                HStack(spacing: 10) {
                    Button {
                        scannerState = .scanning
                        rearmToken &+= 1
                    } label: {
                        Text("Try again")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(overlayPalette.inkOnAccent)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(overlayPalette.energyMid)
                            )
                    }
                    .buttonStyle(.plain)

                    if let onChooseOtherOptions {
                        Button {
                            dismiss()
                            onChooseOtherOptions()
                        } label: {
                            Text("Other options")
                                .font(.body.weight(.medium))
                                .foregroundStyle(overlayPalette.inkPrimary)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(overlayPalette.surfaceRaised)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                .strokeBorder(overlayPalette.boundaryStrong, lineWidth: 1)
                                        )
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: 460)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(overlayPalette.surfaceElevated)
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(overlayPalette.statusWarning.opacity(0.65), lineWidth: 1)
                    )
            )

        case .cameraDenied:
            cameraRecoveryCard(
                title: "Camera access is turned off",
                detail: "Allow camera access in iPad Settings to scan the pairing code, or connect using another option.",
                showSettingsButton: true
            )

        case .cameraUnavailable:
            cameraRecoveryCard(
                title: "Camera unavailable",
                detail: "No camera is available right now. Connect using USB cable, Wi-Fi discovery, or your Mac's IP address.",
                showSettingsButton: false
            )
        }
    }

    private func cameraRecoveryCard(
        title: String,
        detail: String,
        showSettingsButton: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "camera.fill")
                    .foregroundStyle(overlayPalette.statusWarning)
                Text(title)
                    .font(.headline)
                    .foregroundStyle(overlayPalette.inkPrimary)
            }

            Text(detail)
                .font(.subheadline)
                .foregroundStyle(overlayPalette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                if showSettingsButton,
                   let settingsURL = URL(string: UIApplication.openSettingsURLString) {
                    Button {
                        UIApplication.shared.open(settingsURL)
                    } label: {
                        Text("Open Settings")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(overlayPalette.inkOnAccent)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(overlayPalette.energyMid)
                            )
                    }
                    .buttonStyle(.plain)
                }

                if let onChooseOtherOptions {
                    Button {
                        dismiss()
                        onChooseOtherOptions()
                    } label: {
                        Text("Other connection options")
                            .font(.body.weight(.medium))
                            .foregroundStyle(overlayPalette.inkPrimary)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(overlayPalette.surfaceRaised)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .strokeBorder(overlayPalette.boundaryStrong, lineWidth: 1)
                                    )
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(18)
        .frame(maxWidth: 480)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(overlayPalette.surfaceElevated)
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(overlayPalette.boundaryStrong, lineWidth: 1)
                )
        )
    }

    private func handleDetectedCode(_ code: String) {
        switch PairingProfileStore.shared.decodeResult(code) {
        case .valid(let profile):
            onValidatedProfile(profile)
            dismiss()
        case .expired(let macName):
            if let macName {
                scannerState = .expiredCode("This pairing code from \(macName) has expired. Refresh it on your Mac and try again.")
            } else {
                scannerState = .expiredCode("This pairing code has expired. Refresh it on your Mac and try again.")
            }
        case .invalid:
            scannerState = .invalidCode("That QR code is not a Tactor pairing code.")
        }
    }

    private var reticleOverlay: some View {
        let size: CGFloat = 244
        let arm: CGFloat = 30
        return ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(overlayPalette.boundaryStrong, lineWidth: 1)
                .frame(width: size, height: size)

            Path { path in
                // Top-left
                path.move(to: CGPoint(x: 0, y: arm))
                path.addLine(to: CGPoint(x: 0, y: 0))
                path.addLine(to: CGPoint(x: arm, y: 0))
                // Top-right
                path.move(to: CGPoint(x: size - arm, y: 0))
                path.addLine(to: CGPoint(x: size, y: 0))
                path.addLine(to: CGPoint(x: size, y: arm))
                // Bottom-left
                path.move(to: CGPoint(x: 0, y: size - arm))
                path.addLine(to: CGPoint(x: 0, y: size))
                path.addLine(to: CGPoint(x: arm, y: size))
                // Bottom-right
                path.move(to: CGPoint(x: size - arm, y: size))
                path.addLine(to: CGPoint(x: size, y: size))
                path.addLine(to: CGPoint(x: size, y: size - arm))
            }
            .stroke(
                overlayPalette.energyMid,
                style: StrokeStyle(lineWidth: 3.0, lineCap: .round, lineJoin: .round)
            )
            .shadow(
                color: (!overlayPalette.isHighContrast && !reduceMotion)
                    ? overlayPalette.energyMid.opacity(0.35)
                    : .clear,
                radius: 6
            )
            .frame(width: size, height: size)
        }
    }
}

private enum CameraFailureReason {
    case denied
    case unavailable
}

private struct CameraScanner: UIViewControllerRepresentable {
    let rearmToken: Int
    let onReady: () -> Void
    let onCode: (String) -> Void
    let onError: (CameraFailureReason) -> Void

    func makeUIViewController(context: Context) -> CameraScannerController {
        let controller = CameraScannerController()
        controller.onReady = onReady
        controller.onCode = onCode
        controller.onError = onError
        controller.lastRearmToken = rearmToken
        return controller
    }

    func updateUIViewController(_ uiViewController: CameraScannerController, context: Context) {
        uiViewController.onReady = onReady
        uiViewController.onCode = onCode
        uiViewController.onError = onError
        uiViewController.rearmIfNeeded(token: rearmToken)
    }
}

private final class CameraScannerController: UIViewController, @preconcurrency AVCaptureMetadataOutputObjectsDelegate {
    var onReady: (() -> Void)?
    var onCode: ((String) -> Void)?
    var onError: ((CameraFailureReason) -> Void)?
    var lastRearmToken: Int = 0

    private let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "com.tactor.qr.session")
    private var preview: AVCaptureVideoPreviewLayer?
    private var isConfigured = false
    private var hasDelivered = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        requestCamera()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        let session = self.session
        sessionQueue.async {
            if session.isRunning {
                session.stopRunning()
            }
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        preview?.frame = view.bounds
    }

    func rearmIfNeeded(token: Int) {
        guard token != lastRearmToken else { return }
        lastRearmToken = token
        hasDelivered = false
        guard isConfigured else { return }
        let session = self.session
        sessionQueue.async { [weak self] in
            if !session.isRunning {
                session.startRunning()
            }
            DispatchQueue.main.async {
                self?.onReady?()
            }
        }
    }

    private func requestCamera() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configure()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    if granted {
                        self?.configure()
                    } else {
                        self?.onError?(.denied)
                    }
                }
            }
        case .denied, .restricted:
            onError?(.denied)
        @unknown default:
            onError?(.unavailable)
        }
    }

    private func configure() {
        guard let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            onError?(.unavailable)
            return
        }
        session.addInput(input)
        let output = AVCaptureMetadataOutput()
        guard session.canAddOutput(output) else {
            onError?(.unavailable)
            return
        }
        session.addOutput(output)
        output.setMetadataObjectsDelegate(self, queue: .main)
        output.metadataObjectTypes = [.qr]

        let preview = AVCaptureVideoPreviewLayer(session: session)
        preview.videoGravity = .resizeAspectFill
        preview.frame = view.bounds
        view.layer.addSublayer(preview)
        self.preview = preview
        isConfigured = true

        let session = self.session
        sessionQueue.async { [weak self] in
            if !session.isRunning {
                session.startRunning()
            }
            DispatchQueue.main.async {
                self?.onReady?()
            }
        }
    }

    func metadataOutput(
        _ output: AVCaptureMetadataOutput,
        didOutput metadataObjects: [AVMetadataObject],
        from connection: AVCaptureConnection
    ) {
        guard !hasDelivered,
              let object = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
              object.type == .qr,
              let value = object.stringValue else {
            return
        }
        hasDelivered = true
        let session = self.session
        sessionQueue.async {
            if session.isRunning {
                session.stopRunning()
            }
        }
        onCode?(value)
    }
}
