import SwiftUI
import VPadProtocol

struct WorkspaceView: View {
    @StateObject private var coordinator = SessionCoordinator()
    @StateObject private var pencil = PencilProManager()

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var showQRScanner = false
    @State private var showConnectionOptions = false
    @State private var showAccessibilitySteps = false

    var body: some View {
        Group {
            if coordinator.presentationState.surfaceMode == .firstLaunch {
                ConnectMacView(
                    coordinator: coordinator,
                    onScanPairingCode: { showQRScanner = true },
                    onOpenConnectionOptions: { showConnectionOptions = true }
                )
            } else {
                HardwareWorkspaceView(
                    coordinator: coordinator,
                    pencil: pencil,
                    onScanPairingCode: { showQRScanner = true },
                    onOpenConnectionOptions: { showConnectionOptions = true },
                    onShowAccessibilitySteps: { showAccessibilitySteps = true }
                )
            }
        }
        .animation(
            TactorMotion.resolve(TactorMotion.handoff, reduceMotion: reduceMotion),
            value: coordinator.presentationState.surfaceMode
        )
        .onAppear {
            coordinator.bootstrapSessionIfNeeded()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                coordinator.handleForegroundReturn()
            } else {
                pencil.cancelActiveCanvasInputs()
                coordinator.setKeyboardBlockingInput(false)
                ModifierState.shared.clear()
                SafetyGestureState.shared.clear()
                UDPClient.shared.send(VPadPacket.keyboardPress(keyCode: 0, phase: .cancelled, modifiers: 0))
                UDPClient.shared.send(VPadPacket.trackpadMove(dx: 0, dy: 0, modifiers: 0))
                UDPClient.shared.sendImmediateResetHeartbeat()
                pencil.radialMenuCenter = nil
            }
        }
        .fullScreenCover(isPresented: $showQRScanner) {
            QRScannerView(
                onValidatedProfile: { profile in
                    coordinator.beginPairing(with: profile)
                },
                onChooseOtherOptions: {
                    showConnectionOptions = true
                },
                onCancel: {
                    coordinator.cancelPendingPairing()
                }
            )
        }
        .sheet(isPresented: $showConnectionOptions) {
            ConnectionOptionsSheet(
                coordinator: coordinator,
                onScanPairingCode: {
                    showQRScanner = true
                }
            )
        }
        .sheet(isPresented: $showAccessibilitySteps) {
            AccessibilityStepsSheet(coordinator: coordinator)
        }
    }
}
