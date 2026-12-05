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

    private var fnColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 8), count: compact ? 4 : 6)
    }

    private var systemColumns: [GridItem] {
        [GridItem(.adaptive(minimum: compact ? 108 : 124), spacing: 8)]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HardwarePanelCard(
                title: "Function Keys",
                badge: coordinator.activeProfile.name
            ) {
                LazyVGrid(columns: fnColumns, spacing: 8) {
                    ForEach(FunctionKey.allCases) { key in
                        functionButton(key)
                    }
                }
            }

            HardwarePanelCard(title: "System Controls") {
                LazyVGrid(columns: systemColumns, spacing: 8) {
                    systemButton(.brightnessDown, title: "Bright −", symbol: "sun.min")
                    systemButton(.brightnessUp, title: "Bright +", symbol: "sun.max")
                    systemButton(.missionControl, title: "Mission", symbol: "rectangle.3.group")
                    systemButton(.appExpose, title: "Exposé", symbol: "rectangle.on.rectangle")
                    systemButton(.desktopLeft, title: "Space ←", symbol: "chevron.left.2")
                    systemButton(.desktopRight, title: "Space →", symbol: "chevron.right.2")
                    systemButton(.launchpad, title: "Apps", symbol: "square.grid.3x3")
                    systemButton(.playPause, title: "Play/Pause", symbol: "playpause")
                    systemButton(.previousTrack, title: "Prev", symbol: "backward.end")
                    systemButton(.nextTrack, title: "Next", symbol: "forward.end")
                    systemButton(.volumeDown, title: "Vol −", symbol: "speaker.minus")
                    systemButton(.volumeUp, title: "Vol +", symbol: "speaker.plus")
                    systemButton(.mute, title: "Mute", symbol: "speaker.slash")
                }
            }
        }
    }

    private func functionButton(_ key: FunctionKey) -> some View {
        let customAction = coordinator.actionForFunctionKey(key)
        return HardwareKeycapButton(
            isActive: customAction != nil,
            accent: HardwarePalette.amber,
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
                        .foregroundStyle(.white)
                    if customAction != nil {
                        Spacer(minLength: 2)
                        HardwareLED(color: HardwarePalette.amber, isLit: true, size: 4.5)
                    }
                }
                if let customAction {
                    Text(ActionDisplayFormatter.describe(customAction))
                        .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(HardwarePalette.amber)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 42)
        }
    }

    private func systemButton(_ action: SystemAction, title: String, symbol: String) -> some View {
        HardwareKeycapButton(cornerRadius: 9) {
            coordinator.sendSystemAction(action)
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(HardwarePalette.cyan)
                Text(title)
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 38)
        }
    }
}

struct FunctionPadView: View {
    @ObservedObject var coordinator: SessionCoordinator
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            HardwarePalette.chassis.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Mac Shortcuts")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.55))
                        Text("Function Keys")
                            .font(.system(size: 20, weight: .bold))
                    }
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.white.opacity(0.82))
                            .frame(width: 32, height: 32)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .liquidGlass(in: Circle(), interactive: true)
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
        .preferredColorScheme(.dark)
    }
}
