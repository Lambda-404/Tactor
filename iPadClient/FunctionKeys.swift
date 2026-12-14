import SwiftUI
import UIKit
import VPadProtocol

enum FunctionKey: Int, CaseIterable, Identifiable {
    case f1 = 1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12
    var id: Int { rawValue }
    var title: String { "F\(rawValue)" }

    /// macOS virtual keycodes for F1…F12.
    var virtualKeyCode: UInt16 {
        switch self {
        case .f1: return 122
        case .f2: return 120
        case .f3: return 99
        case .f4: return 118
        case .f5: return 96
        case .f6: return 97
        case .f7: return 98
        case .f8: return 100
        case .f9: return 101
        case .f10: return 109
        case .f11: return 103
        case .f12: return 111
        }
    }

    var modifierMask: ModifierMask { [] }
}

struct FunctionKeysDeckView: View {
    @ObservedObject var coordinator: SessionCoordinator
    var compact: Bool = false

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    private var palette: TactorPalette {
        TactorPalette.resolved(for: colorScheme, contrast: colorSchemeContrast)
    }

    private var fnColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 8), count: compact ? 4 : 6)
    }

    private var systemColumns: [GridItem] {
        [GridItem(.adaptive(minimum: compact ? 108 : 124), spacing: 8)]
    }

    var body: some View {
        let remoteReady = coordinator.canAcceptRemoteInput
        let targetMac = coordinator.lastKnownPeerName ?? coordinator.peerName ?? "Mac"
        let profileSummary = "Target: \(targetMac) · Profile: \(coordinator.activeProfile.name)"

        VStack(alignment: .leading, spacing: 14) {
            if !remoteReady {
                HardwarePanelCard {
                    HStack(spacing: 10) {
                        Image(systemName: "pause.circle.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.statusWarning)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Controls Paused")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(palette.inkPrimary)
                            Text(coordinator.presentationState.statusReason ?? coordinator.presentationState.headline)
                                .font(.caption)
                                .foregroundStyle(palette.inkSecondary)
                        }
                        Spacer()
                    }
                }
            }

            HardwarePanelCard(
                title: "Function Keys",
                badge: profileSummary
            ) {
                LazyVGrid(columns: fnColumns, spacing: 8) {
                    ForEach(FunctionKey.allCases) { key in
                        functionButton(key, enabled: remoteReady)
                    }
                }
            }

            HardwarePanelCard(title: "System Controls", badge: remoteReady ? "Live" : "Paused") {
                LazyVGrid(columns: systemColumns, spacing: 8) {
                    systemButton(.brightnessDown, title: "Bright −", spokenLabel: "Decrease Display Brightness", symbol: "sun.min", enabled: remoteReady)
                    systemButton(.brightnessUp, title: "Bright +", spokenLabel: "Increase Display Brightness", symbol: "sun.max", enabled: remoteReady)
                    systemButton(.missionControl, title: "Mission", spokenLabel: "Mission Control", symbol: "rectangle.3.group", enabled: remoteReady)
                    systemButton(.appExpose, title: "Exposé", spokenLabel: "Application Windows (App Exposé)", symbol: "rectangle.on.rectangle", enabled: remoteReady)
                    systemButton(.desktopLeft, title: "Space ←", spokenLabel: "Move Left a Space", symbol: "chevron.left.2", enabled: remoteReady)
                    systemButton(.desktopRight, title: "Space →", spokenLabel: "Move Right a Space", symbol: "chevron.right.2", enabled: remoteReady)
                    systemButton(.launchpad, title: "Apps", spokenLabel: "Launchpad and Applications", symbol: "square.grid.3x3", enabled: remoteReady)
                    systemButton(.playPause, title: "Play/Pause", spokenLabel: "Play or Pause Media", symbol: "playpause", enabled: remoteReady)
                    systemButton(.previousTrack, title: "Prev", spokenLabel: "Previous Track", symbol: "backward.end", enabled: remoteReady)
                    systemButton(.nextTrack, title: "Next", spokenLabel: "Next Track", symbol: "forward.end", enabled: remoteReady)
                    systemButton(.volumeDown, title: "Vol −", spokenLabel: "Decrease Volume", symbol: "speaker.minus", enabled: remoteReady)
                    systemButton(.volumeUp, title: "Vol +", spokenLabel: "Increase Volume", symbol: "speaker.plus", enabled: remoteReady)
                    systemButton(.mute, title: "Mute", spokenLabel: "Mute Audio", symbol: "speaker.slash", enabled: remoteReady)
                }
            }
        }
    }

    private func functionButton(_ key: FunctionKey, enabled: Bool) -> some View {
        let customAction = coordinator.actionForFunctionKey(key)
        return HardwareKeycapButton(
            isActive: customAction != nil,
            ramp: .warmTactile,
            cornerRadius: 9
        ) {
            if let customAction {
                coordinator.executeAction(customAction)
            } else {
                coordinator.sendFunctionKey(key)
            }
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        } label: {
            VStack(spacing: 3) {
                HStack {
                    Text(key.title)
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .foregroundStyle(palette.inkPrimary)
                    if customAction != nil {
                        Spacer(minLength: 2)
                        HardwareLED(color: palette.tactileMid, isLit: true, size: 4.5)
                    }
                }
                if let customAction {
                    Text(ActionDisplayFormatter.describe(customAction))
                        .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(palette.tactileBadgeInk)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 42)
        }
        .disabled(!enabled)
        .opacity(enabled ? 1.0 : 0.45)
        .accessibilityLabel(
            customAction.map { "\(key.title), \(ActionDisplayFormatter.describe($0))" } ?? key.title
        )
    }

    private func systemButton(
        _ action: SystemAction,
        title: String,
        spokenLabel: String,
        symbol: String,
        enabled: Bool
    ) -> some View {
        HardwareKeycapButton(cornerRadius: 9) {
            coordinator.sendSystemAction(action)
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(palette.energyBadgeInk)
                Text(title)
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 38)
        }
        .disabled(!enabled)
        .opacity(enabled ? 1.0 : 0.45)
        .accessibilityLabel(spokenLabel)
    }
}

struct FunctionPadView: View {
    @ObservedObject var coordinator: SessionCoordinator
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    private var palette: TactorPalette {
        TactorPalette.resolved(for: colorScheme, contrast: colorSchemeContrast)
    }

    var body: some View {
        let targetMac = coordinator.lastKnownPeerName ?? coordinator.peerName ?? "Mac"
        ZStack {
            palette.canvasChassis.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(targetMac) · Profile: \(coordinator.activeProfile.name)")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(palette.inkSecondary)
                        Text("Function Keys & System Controls")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(palette.inkPrimary)
                    }
                    Spacer()
                    HardwareKeycapButton(cornerRadius: 16) {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(palette.inkPrimary)
                            .frame(width: 32, height: 32)
                    }
                    .accessibilityLabel("Close Function Keys")
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 14)

                HardwareDivider()

                ScrollView {
                    FunctionKeysDeckView(coordinator: coordinator, compact: false)
                        .padding(20)
                }
            }
        }
    }
}
