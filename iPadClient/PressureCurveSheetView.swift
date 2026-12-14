import SwiftUI
import UIKit
import VPadProtocol

struct PressureCurveSheetView: View {
    let title: String
    let contextLabel: String
    let saveButtonTitle: String
    let initialConfig: PressureCurveConfiguration
    let canVerifyOnMac: Bool
    let onVerifySample: ((Float32) -> Void)?
    let onSave: (PressureCurveConfiguration) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    @State private var draft: PressureCurveConfiguration
    @State private var previousDraft: PressureCurveConfiguration?
    @State private var lastReadout: (raw: Float32, output: Float32)?
    @State private var clearToken: Int = 0
    @State private var showDiscardConfirmation = false
    @State private var verifyOnMac = false

    private var palette: TactorPalette {
        TactorPalette.resolved(for: colorScheme, contrast: colorSchemeContrast)
    }

    private var hasUnsavedChanges: Bool {
        draft != initialConfig
    }

    init(
        title: String = "Pressure Curve",
        contextLabel: String,
        saveButtonTitle: String = "Save",
        initialConfig: PressureCurveConfiguration,
        canVerifyOnMac: Bool = false,
        onVerifySample: ((Float32) -> Void)? = nil,
        onSave: @escaping (PressureCurveConfiguration) -> Void
    ) {
        self.title = title
        self.contextLabel = contextLabel
        self.saveButtonTitle = saveButtonTitle
        self.initialConfig = initialConfig
        self.canVerifyOnMac = canVerifyOnMac
        self.onVerifySample = onVerifySample
        self.onSave = onSave
        _draft = State(initialValue: initialConfig)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                palette.canvasChassis.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(contextLabel)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(palette.inkPrimary)
                                Text("Adjust how Apple Pencil tip pressure maps to output pressure.")
                                    .font(.footnote)
                                    .foregroundStyle(palette.inkSecondary)
                            }
                            Spacer()
                            if let prev = previousDraft {
                                Button("Undo Edit") {
                                    draft = prev
                                    previousDraft = nil
                                }
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(palette.inkPrimary)
                                .frame(minHeight: 36)
                            }
                            Button("Natural") {
                                previousDraft = draft
                                draft = PressureCurveConfiguration(preset: .natural)
                            }
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(palette.energyBadgeInk)
                            .frame(minHeight: 36)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .tactorSurface(.raised, cornerRadius: 12)

                        HardwarePanelCard(title: "Curve Response", badge: draft.preset.title) {
                            PressureCurveEditorView(
                                config: Binding(
                                    get: { draft },
                                    set: { next in
                                        if next != draft {
                                            previousDraft = draft
                                        }
                                        draft = next
                                    }
                                ),
                                liveInputPressure: lastReadout?.raw
                            )

                            if draft.preset == .custom {
                                HardwareDivider()
                                controlPointSliders
                            }
                        }

                        HardwarePanelCard(
                            title: "Before vs Current Comparison",
                            badge: lastReadout.map {
                                "Tip \(Int(($0.raw * 100).rounded()))% → Out \(Int(($0.output * 100).rounded()))%"
                            }
                        ) {
                            LocalPressurePreviewCanvas(
                                curve: draft,
                                baselineCurve: initialConfig,
                                showComparison: draft != initialConfig,
                                palette: palette,
                                clearToken: clearToken,
                                onSample: { raw, out in
                                    lastReadout = (raw, out)
                                    if verifyOnMac && canVerifyOnMac {
                                        onVerifySample?(out)
                                    }
                                }
                            )
                            .frame(height: 180)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(palette.boundary, lineWidth: 1)
                                    .allowsHitTesting(false)
                            )
                            .accessibilityLabel("Local pressure comparison stroke area")
                            .accessibilityHint("Draw light to heavy to light with Apple Pencil or finger to compare before and current curves")

                            HStack {
                                Text(
                                    draft != initialConfig
                                        ? "Dashed = before (\(initialConfig.preset.title)) · Solid = current (\(draft.preset.title))"
                                        : "Draws locally only; changes apply when you tap \(saveButtonTitle)."
                                )
                                .font(.footnote)
                                .foregroundStyle(palette.inkSecondary)
                                Spacer()
                                Button("Clear") {
                                    clearToken &+= 1
                                    lastReadout = nil
                                }
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(palette.energyBadgeInk)
                                .frame(minHeight: 36)
                            }

                            if canVerifyOnMac, onVerifySample != nil {
                                HardwareDivider()
                                HardwareToggleRow(
                                    title: "Verify on Mac",
                                    subtitle: verifyOnMac
                                        ? "Mac receiving live pressure values — test with a pressure-sensitive brush."
                                        : "Forward test pressure to your Mac app alongside the local preview.",
                                    isOn: $verifyOnMac
                                )
                            }
                        }
                    }
                    .padding(20)
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if hasUnsavedChanges {
                            showDiscardConfirmation = true
                        } else {
                            dismiss()
                        }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saveButtonTitle) {
                        onSave(draft)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .confirmationDialog(
                "Discard unsaved pressure curve changes?",
                isPresented: $showDiscardConfirmation,
                titleVisibility: .visible
            ) {
                Button("Discard Changes", role: .destructive) {
                    dismiss()
                }
                Button("Keep Editing", role: .cancel) {}
            }
        }
        .interactiveDismissDisabled(hasUnsavedChanges)
    }

    private var controlPointSliders: some View {
        VStack(spacing: 10) {
            HardwareSliderRow(
                title: "Low Pressure Gain",
                valueText: "\(Int((draft.controlPoint1.y * 100).rounded()))%",
                value: Binding(
                    get: { Double(draft.controlPoint1.y) },
                    set: { nextY in
                        previousDraft = draft
                        draft.updateControlPoints(
                            p1: CGPoint(x: draft.controlPoint1.x, y: nextY),
                            p2: draft.controlPoint2
                        )
                    }
                ),
                range: 0...1,
                step: 0.02
            )
            HardwareSliderRow(
                title: "High Pressure Gain",
                valueText: "\(Int((draft.controlPoint2.y * 100).rounded()))%",
                value: Binding(
                    get: { Double(draft.controlPoint2.y) },
                    set: { nextY in
                        previousDraft = draft
                        draft.updateControlPoints(
                            p1: draft.controlPoint1,
                            p2: CGPoint(x: draft.controlPoint2.x, y: nextY)
                        )
                    }
                ),
                range: 0...1,
                step: 0.02
            )
        }
    }
}

private struct LocalPressureSample {
    let point: CGPoint
    let rawPressure: Float32
}

private struct LocalPressurePreviewCanvas: UIViewRepresentable {
    let curve: PressureCurveConfiguration
    let baselineCurve: PressureCurveConfiguration
    let showComparison: Bool
    let palette: TactorPalette
    let clearToken: Int
    let onSample: (Float32, Float32) -> Void

    func makeUIView(context: Context) -> LocalPressurePreviewUIView {
        let view = LocalPressurePreviewUIView()
        view.curve = curve
        view.baselineCurve = baselineCurve
        view.showComparison = showComparison
        view.palette = palette
        view.onSample = onSample
        view.lastClearToken = clearToken
        return view
    }

    func updateUIView(_ uiView: LocalPressurePreviewUIView, context: Context) {
        uiView.curve = curve
        uiView.baselineCurve = baselineCurve
        uiView.showComparison = showComparison
        uiView.palette = palette
        uiView.onSample = onSample
        if clearToken != uiView.lastClearToken {
            uiView.lastClearToken = clearToken
            uiView.clearStrokes()
        }
    }
}

@MainActor
private final class LocalPressurePreviewUIView: UIView {
    var curve: PressureCurveConfiguration = PressureCurveConfiguration() {
        didSet {
            if oldValue != curve {
                setNeedsDisplay()
            }
        }
    }
    var baselineCurve: PressureCurveConfiguration = PressureCurveConfiguration() {
        didSet {
            if oldValue != baselineCurve {
                setNeedsDisplay()
            }
        }
    }
    var showComparison: Bool = false {
        didSet {
            if oldValue != showComparison {
                setNeedsDisplay()
            }
        }
    }
    var palette: TactorPalette = .dark() {
        didSet {
            if oldValue.isDark != palette.isDark {
                setNeedsDisplay()
            }
        }
    }
    var lastClearToken: Int = 0
    var onSample: ((Float32, Float32) -> Void)?

    private var strokes: [[LocalPressureSample]] = []
    private var currentStrokeIndex: Int?
    private var simulatedStep: Int = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = false
        contentMode = .redraw
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    func clearStrokes() {
        strokes.removeAll()
        currentStrokeIndex = nil
        setNeedsDisplay()
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        simulatedStep = 0
        strokes.append([])
        currentStrokeIndex = strokes.count - 1
        appendSample(for: touch)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        let samples = event?.coalescedTouches(for: touch) ?? [touch]
        for sample in samples {
            appendSample(for: sample)
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        appendSample(for: touch)
        currentStrokeIndex = nil
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        currentStrokeIndex = nil
    }

    private func appendSample(for touch: UITouch) {
        guard let idx = currentStrokeIndex else { return }
        let pt = touch.location(in: self)
        let raw: Float32
        if touch.maximumPossibleForce > 0 {
            raw = min(max(Float32(touch.force / touch.maximumPossibleForce), 0.02), 1.0)
        } else {
            // Finger fallback: smooth pressure bell across the stroke
            simulatedStep += 1
            let phase = min(Float32(simulatedStep) / 28.0, 1.0)
            raw = 0.15 + 0.80 * sin(phase * .pi)
        }
        strokes[idx].append(LocalPressureSample(point: pt, rawPressure: raw))
        onSample?(raw, curve.apply(raw))
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        ctx.setFillColor(palette.uiCanvasPad.cgColor)
        ctx.fill(bounds)

        if strokes.isEmpty {
            let prompt = "Draw light → heavy → light to compare curves"
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.preferredFont(forTextStyle: .subheadline),
                .foregroundColor: palette.uiInkPrimary.withAlphaComponent(0.5)
            ]
            let size = (prompt as NSString).size(withAttributes: attrs)
            let origin = CGPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2)
            (prompt as NSString).draw(at: origin, withAttributes: attrs)
            return
        }

        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        // Draw "Before" baseline ghost stroke underneath when curve changed
        if showComparison {
            for stroke in strokes where stroke.count >= 2 {
                for i in 1..<stroke.count {
                    let prev = stroke[i - 1]
                    let curr = stroke[i]
                    let out = CGFloat(baselineCurve.apply(curr.rawPressure))
                    let width = 1.5 + out * 15.0
                    ctx.setStrokeColor(palette.uiInkPrimary.withAlphaComponent(0.22).cgColor)
                    ctx.setLineWidth(width)
                    ctx.beginPath()
                    ctx.move(to: prev.point)
                    ctx.addLine(to: curr.point)
                    ctx.strokePath()
                }
            }
        }

        for stroke in strokes {
            guard !stroke.isEmpty else { continue }
            if stroke.count == 1 {
                let s = stroke[0]
                let out = CGFloat(curve.apply(s.rawPressure))
                let width = 1.5 + out * 15.0
                ctx.setFillColor(palette.uiEnergyMid.withAlphaComponent(0.35 + out * 0.65).cgColor)
                ctx.fillEllipse(in: CGRect(x: s.point.x - width / 2, y: s.point.y - width / 2, width: width, height: width))
                continue
            }

            for i in 1..<stroke.count {
                let prev = stroke[i - 1]
                let curr = stroke[i]
                let out = CGFloat(curve.apply(curr.rawPressure))
                let width = 1.5 + out * 15.0
                ctx.setStrokeColor(palette.uiEnergyMid.withAlphaComponent(0.35 + out * 0.65).cgColor)
                ctx.setLineWidth(width)
                ctx.beginPath()
                ctx.move(to: prev.point)
                ctx.addLine(to: curr.point)
                ctx.strokePath()
            }
        }
    }
}
