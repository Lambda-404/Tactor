import SwiftUI

struct TouchpadSettingsView: View {
    @ObservedObject var store: TouchpadSettingsStore
    let embedded: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    @State private var draft: TouchpadSettings
    @State private var showHelp = false
    @State private var showFineTuning = false
    @State private var comparingBase = false
    @State private var testCursorOffset: CGSize = .zero
    @State private var testVelocityPtPerSec: Double = 0
    @State private var lastTestLocation: CGPoint?
    @State private var lastTestTimestamp: TimeInterval = 0
    @State private var testFilter = TouchpadMotionFilter()

    private var palette: TactorPalette {
        TactorPalette.resolved(for: colorScheme, contrast: colorSchemeContrast)
    }

    init(store: TouchpadSettingsStore = .shared, embedded: Bool = false) {
        self.store = store
        self.embedded = embedded
        _draft = State(initialValue: store.settings)
    }

    var body: some View {
        Group {
            if embedded {
                touchpadContent
            } else {
                ZStack {
                    palette.canvasChassis.ignoresSafeArea()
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
        HStack(spacing: 12) {
            HardwareKeycapButton(cornerRadius: 17) {
                showHelp = true
            } label: {
                Image(systemName: "questionmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(palette.inkPrimary)
                    .frame(width: 34, height: 34)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("Calibration")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.inkSecondary)
                Text("Touchpad Feel")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(palette.inkPrimary)
            }

            Spacer()

            HardwareKeycapButton(cornerRadius: 16) {
                draft = .balanced
            } label: {
                Text("Reset")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
            }

            HardwareKeycapButton(isActive: true, cornerRadius: 16) {
                dismiss()
            } label: {
                Text("Done")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.energyBadgeInk)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }

    private var touchpadContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            quickTestPad
            quickPresets
            responseScope
            fineTuningDisclosure
            drag
            scrollAndZoom
            feedbackOptions

            if embedded {
                HStack {
                    Spacer()
                    HardwareKeycapButton(cornerRadius: 9) {
                        draft = .balanced
                    } label: {
                        Label("Reset Touchpad Defaults", systemImage: "arrow.counterclockwise")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(palette.inkSecondary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                    }
                }
            }
        }
    }

    private var activeDisplayedSettings: TouchpadSettings {
        comparingBase ? draft.applying(draft.basePreset) : draft
    }

    private var quickTestPad: some View {
        HardwarePanelCard(
            title: "Quick Feel Test",
            badge: testVelocityPtPerSec > 0 ? "\(Int(testVelocityPtPerSec.rounded())) pt/s" : "Drag Here"
        ) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(palette.surfaceRecessed)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(palette.boundary, lineWidth: 1)
                    )

                // Near and far targets to try slow precision vs fast flicks
                HStack {
                    HStack(spacing: 14) {
                        Circle().strokeBorder(palette.boundaryStrong, lineWidth: 1.5).frame(width: 14, height: 14)
                        Circle().strokeBorder(palette.boundaryStrong, lineWidth: 1.5).frame(width: 14, height: 14)
                    }
                    Spacer()
                    Circle().strokeBorder(palette.energyMid.opacity(0.6), lineWidth: 1.5).frame(width: 20, height: 20)
                }
                .padding(.horizontal, 24)

                Circle()
                    .fill(palette.energyMid)
                    .frame(width: 12, height: 12)
                    .offset(testCursorOffset)

                if testVelocityPtPerSec == 0 && testCursorOffset == .zero {
                    Text("Swipe between targets to feel speed vs slow precision")
                        .font(.caption)
                        .foregroundStyle(palette.inkMuted)
                }
            }
            .frame(height: 82)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let now = Date.timeIntervalSinceReferenceDate
                        if let last = lastTestLocation {
                            let dt = max(now - lastTestTimestamp, 1.0 / 240.0)
                            let dx = Double(value.location.x - last.x)
                            let dy = Double(value.location.y - last.y)
                            testVelocityPtPerSec = min(hypot(dx, dy) / dt, 2100)
                            let out = testFilter.process(dx: dx, dy: dy, now: now, settings: activeDisplayedSettings)
                            testCursorOffset = CGSize(
                                width: min(max(testCursorOffset.width + CGFloat(out.0) * 0.5, -110), 110),
                                height: min(max(testCursorOffset.height + CGFloat(out.1) * 0.5, -28), 28)
                            )
                        } else {
                            testFilter.reset()
                        }
                        lastTestLocation = value.location
                        lastTestTimestamp = now
                    }
                    .onEnded { _ in
                        lastTestLocation = nil
                        testVelocityPtPerSec = 0
                        testCursorOffset = .zero
                        testFilter.reset()
                    }
            )
        }
    }

    private var quickPresets: some View {
        let badgeText = draft.preset == .custom
            ? "Custom (from \(draft.basePreset.title))"
            : draft.preset.title
        return HardwarePanelCard(title: "Presets", badge: badgeText) {
            HStack(spacing: 8) {
                ForEach([TouchpadPreset.precise, .balanced, .swift]) { preset in
                    let selected = draft.preset == preset
                    HardwareKeycapButton(isActive: selected, cornerRadius: 10) {
                        comparingBase = false
                        draft = draft.applying(preset)
                    } label: {
                        VStack(spacing: 5) {
                            HStack {
                                HardwareLED(color: palette.energyMid, isLit: selected, size: 5)
                                Spacer()
                                Image(systemName: preset.symbol)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(selected ? palette.energyBadgeInk : palette.inkSecondary)
                            }
                            Text(preset.title)
                                .font(.system(size: 13, weight: .bold, design: .rounded))
                                .foregroundStyle(palette.inkPrimary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text(preset.subtitle)
                                .font(.system(size: 10.5, design: .rounded))
                                .foregroundStyle(palette.inkSecondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .lineLimit(1)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity)
                    }
                }
            }

            if draft.preset == .custom {
                HStack(spacing: 8) {
                    HardwareKeycapButton(isActive: comparingBase, cornerRadius: 8) {
                        comparingBase.toggle()
                    } label: {
                        Text(comparingBase ? "Showing \(draft.basePreset.title)" : "Compare with \(draft.basePreset.title)")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 34)
                    }

                    HardwareKeycapButton(cornerRadius: 8) {
                        comparingBase = false
                        draft = draft.applying(draft.basePreset)
                    } label: {
                        Text("Revert to \(draft.basePreset.title)")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 34)
                    }
                }
            }
        }
    }

    private var responseScope: some View {
        let shown = activeDisplayedSettings
        return HardwarePanelCard(
            title: "Response Curve",
            badge: String(format: "%.2fx base", shown.pointerSpeed)
        ) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .center, spacing: 6) {
                    Text("Gain (×)")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(palette.inkMuted)
                        .frame(width: 44, alignment: .leading)

                    GeometryReader { geo in
                        let w = geo.size.width
                        let h = geo.size.height
                        ZStack {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(palette.surfaceRecessed)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .strokeBorder(palette.boundary, lineWidth: 1)
                                )

                            Path { path in
                                for frac in [0.25, 0.5, 0.75] {
                                    path.move(to: CGPoint(x: w * frac, y: 0))
                                    path.addLine(to: CGPoint(x: w * frac, y: h))
                                    path.move(to: CGPoint(x: 0, y: h * frac))
                                    path.addLine(to: CGPoint(x: w, y: h * frac))
                                }
                            }
                            .stroke(palette.boundary.opacity(0.65), lineWidth: 1)

                            // 1.0x baseline
                            let baselineY = (1.0 - min(max(1.0 / 6.0, 0.02), 0.96)) * h
                            Path { path in
                                path.move(to: CGPoint(x: 0, y: baselineY))
                                path.addLine(to: CGPoint(x: w, y: baselineY))
                            }
                            .stroke(palette.inkMuted.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))

                            Path { path in
                                let samples = 48
                                for idx in 0...samples {
                                    let norm = Double(idx) / Double(samples)
                                    let speed = norm * 2100.0
                                    let fastGain = 1 + shown.acceleration * min(speed / 1500.0, 1.4)
                                    let slowGain = max(0.22, 1 - shown.slowPrecision * 0.45 * max(0, 1 - speed / 600.0))
                                    let gain = shown.pointerSpeed * fastGain * slowGain
                                    let clamped = min(max(gain / 6.0, 0.02), 0.96)
                                    let pt = CGPoint(x: norm * w, y: (1.0 - clamped) * h)
                                    if idx == 0 {
                                        path.move(to: pt)
                                    } else {
                                        path.addLine(to: pt)
                                    }
                                }
                            }
                            .stroke(
                                palette.linearRamp(.coolEnergy, startPoint: .leading, endPoint: .trailing),
                                style: StrokeStyle(lineWidth: 2.2, lineCap: .round)
                            )

                            if testVelocityPtPerSec > 0 {
                                let norm = min(max(testVelocityPtPerSec / 2100.0, 0), 1)
                                let fastGain = 1 + shown.acceleration * min(testVelocityPtPerSec / 1500.0, 1.4)
                                let slowGain = max(0.22, 1 - shown.slowPrecision * 0.45 * max(0, 1 - testVelocityPtPerSec / 600.0))
                                let gain = shown.pointerSpeed * fastGain * slowGain
                                let clamped = min(max(gain / 6.0, 0.02), 0.96)
                                Circle()
                                    .fill(palette.tactileMid)
                                    .frame(width: 8, height: 8)
                                    .position(x: norm * w, y: (1.0 - clamped) * h)
                            }
                        }
                    }
                    .frame(height: 78)
                }

                HStack {
                    Text("0 pt/s")
                    Spacer()
                    Text("Finger Speed (pt/s) · Dashed = 1.0×")
                    Spacer()
                    Text("2100")
                }
                .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                .foregroundStyle(palette.inkMuted)
                .padding(.leading, 50)
            }
        }
    }

    private var fineTuningDisclosure: some View {
        HardwarePanelCard(title: "Fine Tuning") {
            DisclosureGroup("Adjust Speed & Filtering Sliders", isExpanded: $showFineTuning) {
                VStack(alignment: .leading, spacing: 14) {
                    motionCurveContent
                    HardwareDivider()
                    feelContent
                }
                .padding(.top, 10)
            }
            .tint(palette.energyMid)
        }
    }

    private var motionCurveContent: some View {
        VStack(alignment: .leading, spacing: 10) {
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

    private var feelContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            customSliderRow(
                title: "Jitter Filter",
                value: $draft.jitterFilter,
                range: 0...1,
                step: 0.01,
                valueText: "\(Int((draft.jitterFilter * 100).rounded()))%",
                description: "Suppresses micro-tremor below the noise floor."
            )
            HardwareDivider()
            customSliderRow(
                title: "Smoothing",
                value: $draft.smoothing,
                range: 0...1,
                step: 0.01,
                valueText: "\(Int((draft.smoothing * 100).rounded()))%",
                description: "Higher steadies cursor paths; lower maximizes immediacy."
            )
            HardwareDivider()
            customSliderRow(
                title: "Stop Smoothing",
                value: $draft.stopSmoothing,
                range: 0...1,
                step: 0.01,
                valueText: "\(Int((draft.stopSmoothing * 100).rounded()))%",
                description: "Brief decay inertia when lifting your finger; 0% disables."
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
            .disabled(!draft.holdToDrag)
            .opacity(draft.holdToDrag ? 1.0 : 0.45)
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

    private var feedbackOptions: some View {
        HardwarePanelCard(title: "Feedback") {
            HardwareToggleRow(
                title: "Show touch indicator",
                subtitle: "Render a calibrated reticle under finger contacts.",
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
