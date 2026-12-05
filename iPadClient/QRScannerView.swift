import AVFoundation
import SwiftUI
import UIKit

struct QRScannerView: View {
    let onCode: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var error: String?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            CameraScanner(onCode: { code in
                onCode(code)
                dismiss()
            }, onError: { message in
                error = message
            })
            .ignoresSafeArea()

            // Hardware viewfinder reticles
            reticleOverlay
                .allowsHitTesting(false)

            VStack {
                HStack(spacing: 12) {
                    Text("Scan Mac QR")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(.white)
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.white.opacity(0.88))
                            .frame(width: 32, height: 32)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .liquidGlass(in: Circle(), interactive: true)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .liquidGlass(in: Capsule(style: .continuous))
                .padding(.horizontal, 18)
                .padding(.top, 14)

                Spacer()

                HStack(spacing: 10) {
                    Circle()
                        .fill(error == nil ? HardwarePalette.cyan : HardwarePalette.amber)
                        .frame(width: 7, height: 7)
                    if let error {
                        Text(error)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(HardwarePalette.amber)
                    } else {
                        Text("Point the camera at the Mac's Pair iPad QR code")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.white.opacity(0.92))
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 11)
                .liquidGlass(in: Capsule(style: .continuous))
                .padding(.bottom, 36)
            }
        }
        .preferredColorScheme(.dark)
    }

    private var reticleOverlay: some View {
        let size: CGFloat = 240
        let arm: CGFloat = 28
        return ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.white.opacity(0.16), lineWidth: 1)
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
            .stroke(Color.white.opacity(0.85), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size)
        }
    }
}

private struct CameraScanner: UIViewControllerRepresentable {
    let onCode: (String) -> Void
    let onError: (String) -> Void

    func makeUIViewController(context: Context) -> CameraScannerController {
        let controller = CameraScannerController()
        controller.onCode = onCode
        controller.onError = onError
        return controller
    }

    func updateUIViewController(_ uiViewController: CameraScannerController, context: Context) {}
}

private final class CameraScannerController: UIViewController, @preconcurrency AVCaptureMetadataOutputObjectsDelegate {
    var onCode: ((String) -> Void)?
    var onError: ((String) -> Void)?

    private let session = AVCaptureSession()
    private var preview: AVCaptureVideoPreviewLayer?
    private var hasDelivered = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        requestCamera()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        preview?.frame = view.bounds
    }

    private func requestCamera() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configure()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    if granted { self?.configure() }
                    else { self?.onError?("Camera access is required to scan the pairing QR.") }
                }
            }
        default:
            onError?("Camera access is disabled. Enable it in Settings → VirtualTabletPad → Camera.")
        }
    }

    private func configure() {
        guard let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            onError?("No camera is available on this device.")
            return
        }
        session.addInput(input)
        let output = AVCaptureMetadataOutput()
        guard session.canAddOutput(output) else {
            onError?("Unable to read QR codes.")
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
        session.startRunning()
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
        session.stopRunning()
        onCode?(value)
    }
}
