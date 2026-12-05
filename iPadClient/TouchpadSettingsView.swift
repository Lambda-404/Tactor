import SwiftUI

struct TouchpadSettingsView: View {
    @ObservedObject var store: TouchpadSettingsStore
    let embedded: Bool
    @Environment(\.dismiss) private var dismiss

    @State private var draft: TouchpadSettings
    @State private var showHelp = false

    init(store: TouchpadSettingsStore = .shared, embedded: Bool = false) {
        self.store = store
        self.embedded = embedded
        _draft = State(initialValue: store.settings)
    }

    var body: some View {
        Group {
            if embedded {
                ScrollView {
                    touchpadContent
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)
                }
            } else {
                ZStack {
                    HardwarePalette.chassis.ignoresSafeArea()
                    VStack(spacing: 0) {
                        standaloneHeader
                        HardwareDivider()
                        ScrollView {
                            touchpadContent
                                .padding(.horizontal, 20)
                                .padding(.vertical, 16)
                        }
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
        .onChange(of: draft) { _, next in
            store.update(next)
        }
        .alert("Touchpad Calibration", isPresented: $showHelp) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Motion filtering runs locally at up to 240 Hz before packets are encrypted. Adjust sliders while testing on the adjacent trackpad deck.")
        }
    }

    private var standaloneHeader: some View {
        LiquidGlassGroup(spacing: 8) {
            HStack(spacing: 12) {
                Button {
                    showHelp = true
                } label: {
                    Image(systemName: "questionmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white.opacity(0.86))
                        .frame(width: 34, height: 34)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .liquidGlass(in: Circle(), interactive: true)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Calibration")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.55))
                    Text("Touchpad Feel")
                        .font(.system(size: 18, weight: .bold))
                }

                Spacer()

                Button {
                    draft = .balanced
                } label: {
                    Text("Reset")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.86))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.plain)
                .liquidGlass(in: Capsule(style: .continuous), interactive: true)

                Button {
                    dismiss()
                } label: {
                    Text("Done")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(HardwarePalette.cyan)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.plain)
                .liquidGlass(in: Capsule(style: .continuous), tint: HardwarePalette.cyan.opacity(0.35), interactive: true)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
        }
    }

    private var touchpadContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            quickPresets
            responseScope
            motionCurve
            feel
            drag
            scrollAndZoom
            appearance

            if embedded {
                HStack {
                    Spacer()
                    HardwareKeycapButton(cornerRadius: 9) {
                        draft = .balanced
                    } label: {
                        Label("Reset Touchpad Defaults", systemImage: "arrow.counterclockwise")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.82))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                    }
                }
            }
        }
    }

    private var quickPresets: some View {
        HardwarePanelCard(title: "Presets", badge: draft.preset.title) {
            HStack(spacing: 8) {
                ForEach([TouchpadPreset.precise, .balanced, .swift]) { preset in
                    let selected = draft.preset == preset
                    HardwareKeycapButton(isActive: selected, cornerRadius: 10) {
                        draft = draft.applying(preset)
                    } label: {
                        VStack(spacing: 5) {
                            HStack {
                                HardwareLED(color: HardwarePalette.cyan, isLit: selected, size: 5)
                                Spacer()
                                Image(systemName: preset.symbol)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(selected ? HardwarePalette.cyan : .white.opacity(0.75))
                            }
                            Text(preset.title)
                                .font(.system(size: 13, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text(preset.subtitle)
                                .font(.system(size: 10.5, design: .rounded))
                                .foregroundStyle(.white.opacity(0.55))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .lineLimit(1)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
    }

    private var responseScope: some View {
        HardwarePanelCard(title: "Response Curve", badge: String(format: "%.2fx", draft.pointerSpeed)) {
            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.black.opacity(0.38))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(HardwarePalette.hairline, lineWidth: 1)
                        )

                    Path { path in
                        for frac in [0.25, 0.5, 0.75] {
                            path.move(to: CGPoint(x: w * frac, y: 0))
                            path.addLine(to: CGPoint(x: w * frac, y: h))
                            path.move(to: CGPoint(x: 0, y: h * frac))
                            path.addLine(to: CGPoint(x: w, y: h * frac))
                        }
                    }
                    .stroke(Color.white.opacity(0.06), lineWidth: 1)

                    Path { path in
                        let samples = 48
                        for idx in 0...samples {
                            let norm = Double(idx) / Double(samples)
                            let speed = norm * 2100.0
                            let fastGain = 1 + draft.acceleration * min(speed / 1500.0, 1.4)
                            let slowGain = max(0.22, 1 - draft.slowPrecision * 0.45 * max(0, 1 - speed / 600.0))
                            let gain = draft.pointerSpeed * fastGain * slowGain
                            let clamped = min(max(gain / 6.0, 0.02), 0.96)
                            let pt = CGPoint(x: norm * w, y: (1.0 - clamped) * h)
                            if idx == 0 {
                                path.move(to: pt)
                            } else {
                                path.addLine(to: pt)
                            }
                        }
                    }
                    .stroke(HardwarePalette.cyan, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                }
            }
            .frame(height: 72)
        }
    }

    private var motionCurve: some View {
        HardwarePanelCard(title: "Motion") {
            customSliderRow(
                title: "Pointer Speed",
                value: $draft.pointerSpeed,
                range: 0.5...2.5,
                step: 0.01,
                valueText: String(format: "%.2fx", draft.pointerSpeed),
                description: "Overall movement scale across the Mac desktop."
            )
            HardwareDivider()
            customSliderRow(
                title: "Acceleration",
                value: $draft.acceleration,
                range: 0...2.5,
                step: 0.01,
                valueText: String(format: "%.2fx", draft.acceleration),
                description: "Extra velocity gain on rapid cross-display flicks."
            )
            HardwareDivider()
            customSliderRow(
                title: "Slow Precision",
                value: $draft.slowPrecision,
                range: 0...2,
                step: 0.01,
                valueText: String(format: "%.2fx", draft.slowPrecision),
                description: "Damps slow micro-movements for pixel-accurate targeting."
            )
        }
    }

    private var feel: some View {
        HardwarePanelCard(title: "Filtering") {
            customSliderRow(
                title: "Jitter Filter",
                value: $draft.jitterFilter,
                range: 0...1,
                step: 0.01,
                valueText: String(format: "%.2fx", draft.jitterFilter),
                description: "Suppresses micro-tremor below the noise floor."
            )
            HardwareDivider()
            customSliderRow(
                title: "Smoothing",
                value: $draft.smoothing,
                range: 0...1,
                step: 0.01,
                valueText: String(format: "%.2fx", draft.smoothing),
                description: "Higher steadies cursor paths; lower maximizes immediacy."
            )
            HardwareDivider()
            customSliderRow(
                title: "Stop Smoothing",
                value: $draft.stopSmoothing,
                range: 0...1,
                step: 0.01,
                valueText: String(format: "%.2fx", draft.stopSmoothing),
                description: "Brief decay inertia when lifting your finger; 0 disables."
            )
        }
    }

    private var drag: some View {
        HardwarePanelCard(title: "Drag") {
            HardwareToggleRow(
                title: "Hold to drag",
                subtitle: "Hold one finger stationary to press left button and drag.",
                isOn: $draft.holdToDrag
            )
            HardwareDivider()
            customSliderRow(
                title: "Drag Delay",
                value: $draft.dragDelay,
                range: 0.15...0.8,
                step: 0.05,
                valueText: String(format: "%.2fs", draft.dragDelay),
                description: "Stationary threshold before drag lock engages."
            )
        }
    }

    private var scrollAndZoom: some View {
        HardwarePanelCard(title: "Scroll") {
            customSliderRow(
                title: "Scroll Sensitivity",
                value: $draft.scrollSensitivity,
                range: 0.2...2,
                step: 0.01,
                valueText: "\(Int((draft.scrollSensitivity * 100).rounded()))%",
                description: "Two-finger scroll travel distance."
            )
            HardwareDivider()
            HardwareToggleRow(
                title: "Natural scrolling",
                subtitle: "Content moves in the same direction as your fingers.",
                isOn: Binding(
                    get: { draft.naturalScrolling },
                    set: { draft.naturalScrolling = $0; draft.preset = .custom }
                )
            )
        }
    }

    private var appearance: some View {
        HardwarePanelCard(title: "Feedback") {
            HardwareToggleRow(
                title: "Show touch indicator",
                subtitle: "Render a subtle cyan reticle under finger contacts.",
                isOn: $draft.showTouchIndicator
            )
            HardwareDivider()
            HardwareToggleRow(
                title: "Haptic feedback",
                subtitle: "Tactile click impulse when sending trackpad clicks.",
                isOn: $draft.hapticFeedback
            )
        }
    }

    private func customSliderRow(
        title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double,
        valueText: String,
        description: String
    ) -> some View {
        HardwareSliderRow(
            title: title,
            valueText: valueText,
            value: Binding(
                get: { value.wrappedValue },
                set: { newValue in
                    value.wrappedValue = newValue
                    draft.preset = .custom
                }
            ),
            range: range,
            step: step,
            subtitle: description
        )
    }
}
