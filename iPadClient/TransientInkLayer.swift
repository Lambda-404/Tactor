import UIKit

/// A short-lived hue-shifted Indigo -> Cobalt -> Cyan ink ribbon drawn under the Pencil
/// at up to 240 Hz. Uses a lightweight `CAGradientLayer` masked by a zero-allocation
/// quadratic Bezier `CAShapeLayer` so path updates stay synchronous in the hot loop.
@MainActor
final class TransientInkLayer: CALayer {
    private static let maxPoints = 600
    private let gradientLayer = CAGradientLayer()
    private let strokeMask = CAShapeLayer()
    private var points: [CGPoint] = []
    private var fadeTask: Task<Void, Never>?
    private var reduceMotion = false

    override init() {
        super.init()
        configureSublayers()
        applyTheme(palette: .dark(), reduceMotion: false)
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configureSublayers()
        applyTheme(palette: .dark(), reduceMotion: false)
    }

    /// CoreAnimation clones the layer for presentation/animation; without this
    /// override it raises "Use of unimplemented initializer 'init(layer:)'".
    override init(layer: Any) {
        super.init(layer: layer)
    }

    private func configureSublayers() {
        isGeometryFlipped = false

        strokeMask.fillColor = nil
        strokeMask.strokeColor = UIColor.white.cgColor
        strokeMask.lineWidth = 3.0
        strokeMask.lineCap = .round
        strokeMask.lineJoin = .round

        gradientLayer.startPoint = CGPoint(x: 0.0, y: 0.15)
        gradientLayer.endPoint = CGPoint(x: 1.0, y: 0.85)
        gradientLayer.locations = [0.0, 0.52, 1.0]
        gradientLayer.mask = strokeMask
        addSublayer(gradientLayer)
    }

    override func layoutSublayers() {
        super.layoutSublayers()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradientLayer.frame = bounds
        strokeMask.frame = bounds
        CATransaction.commit()
    }

    func updateDisplayScale(_ scale: CGFloat) {
        contentsScale = scale
        gradientLayer.contentsScale = scale
        strokeMask.contentsScale = scale
    }

    func applyTheme(palette: TactorPalette, reduceMotion: Bool) {
        self.reduceMotion = reduceMotion
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradientLayer.colors = [
            palette.uiEnergyBase.cgColor,
            palette.uiEnergyMid.cgColor,
            palette.uiEnergyTip.cgColor
        ]
        if palette.isHighContrast || reduceMotion {
            shadowOpacity = 0
            shadowRadius = 0
        } else {
            shadowColor = palette.uiEnergyMid.cgColor
            shadowOpacity = palette.isDark ? 0.45 : 0.20
            shadowRadius = palette.isDark ? 3.5 : 2.0
            shadowOffset = .zero
        }
        CATransaction.commit()
    }

    func beginStroke() {
        fadeTask?.cancel()
        fadeTask = nil
        removeAnimation(forKey: "fade")
        opacity = 1
        points.removeAll(keepingCapacity: true)
        strokeMask.path = nil
    }

    func append(_ point: CGPoint) {
        points.append(point)
        if points.count > Self.maxPoints {
            points.removeFirst(points.count - Self.maxPoints)
        }
        updatePath()
        scheduleFade()
    }

    func endStroke() {
        scheduleFade()
    }

    func clearNow() {
        fadeTask?.cancel()
        fadeTask = nil
        points.removeAll()
        strokeMask.path = nil
        opacity = 1
        removeAnimation(forKey: "fade")
    }

    private func updatePath() {
        guard let first = points.first else {
            strokeMask.path = nil
            return
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let bezier = UIBezierPath()
        bezier.move(to: first)

        if points.count == 2 {
            bezier.addLine(to: points[1])
        } else if points.count > 2 {
            for index in 1..<(points.count - 1) {
                let current = points[index]
                let next = points[index + 1]
                let midpoint = CGPoint(
                    x: (current.x + next.x) / 2,
                    y: (current.y + next.y) / 2
                )
                bezier.addQuadCurve(to: midpoint, controlPoint: current)
            }
            bezier.addLine(to: points[points.count - 1])
        }

        strokeMask.path = bezier.cgPath
        opacity = 1
        removeAnimation(forKey: "fade")
        CATransaction.commit()
    }

    private func scheduleFade() {
        fadeTask?.cancel()
        fadeTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(720))
            guard !Task.isCancelled, let self else { return }
            self.fadeOut()
        }
    }

    private func fadeOut() {
        guard !points.isEmpty else { return }
        if reduceMotion {
            clearNow()
            return
        }
        let animation = CABasicAnimation(keyPath: "opacity")
        animation.fromValue = 1
        animation.toValue = 0
        animation.duration = 0.55
        animation.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.75, 0.25, 1.0)
        animation.isRemovedOnCompletion = false
        animation.fillMode = .forwards
        opacity = 0
        add(animation, forKey: "fade")

        fadeTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(570))
            guard !Task.isCancelled, let self else { return }
            self.points.removeAll()
            self.strokeMask.path = nil
            self.opacity = 1
            self.removeAnimation(forKey: "fade")
        }
    }
}
