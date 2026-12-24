import AppKit
import QuartzCore
import VocodrCore

final class SquareFaceLayer: CALayer {
    private static let amber = SquareInk.color(0xF6BD6A)
    private static let ember = SquareInk.color(0xE57D3E)
    private static let coral = SquareInk.color(0xFF7A5C)

    private struct Light {
        let glow = CALayer()
        let core = CALayer()
        init(_ color: CGColor, x: Double, y: Double = 0, width: Double, height: Double, in parent: CALayer) {
            setColor(color)
            for layer in [glow, core] {
                layer.position = CGPoint(x: x, y: y)
                parent.addSublayer(layer)
            }
            glow.cornerRadius = width / 2 + 1.8
            core.cornerRadius = width / 2
            resize(width: width, height: height)
        }
        func setColor(_ color: CGColor) {
            glow.backgroundColor = color.copy(alpha: 0.22)
            core.backgroundColor = color
        }
        func resize(width: Double, height: Double) {
            core.bounds.size = CGSize(width: width, height: max(height, width))
            glow.bounds.size = CGSize(width: width + 3.6, height: max(height, width) + 3.6)
        }
    }

    let eyes = CALayer()
    let smile = CAShapeLayer()
    let yawn = CALayer()
    private let blinker = CALayer()
    private let looks = CALayer()
    private let bars = CALayer()
    private let dots = CALayer()
    private let mouth = CALayer()
    private let alert = CALayer()
    private let muted = CALayer()
    private let slash = CAShapeLayer()
    private var eyeLights: [Light] = []
    private var yawnLight: Light?
    private var barLights: [Light] = []
    private var mouthLights: [Light] = []
    private var dotLights: [Light] = []

    override init() {
        super.init()
        eyeLights = [-9.9, 9.9].map { Light(Self.amber, x: $0, width: 6.4, height: 13, in: eyes) }
        let yawnLamp = Light(Self.amber, x: 0, y: 10, width: 9, height: 10, in: yawn)
        yawnLight = yawnLamp
        yawn.opacity = 0
        barLights = (0..<5).map { Light(Self.ember, x: Double($0 - 2) * 9, width: 5.2, height: 5.2, in: bars) }
        mouthLights = (0..<7).map { Light(Self.ember, x: Double($0 - 3) * 4, y: 9, width: 2.4, height: 3, in: mouth) }
        for index in 0..<3 { addDot(index) }
        _ = Light(Self.amber, x: 0, y: -5, width: 5.6, height: 14, in: alert)
        _ = Light(Self.amber, x: 0, y: 9, width: 5.6, height: 5.6, in: alert)
        let grey = SquareInk.color(0xB4BCCB)
        for index in 0..<5 { _ = Light(grey, x: Double(index - 2) * 9, width: 5.2, height: 5.2, in: muted) }
        addLines()
        blinker.addSublayer(eyes)
        for layer in [blinker, smile, yawn] { looks.addSublayer(layer) }
        muted.addSublayer(slash)
        for layer in [looks, bars, dots, mouth, alert, muted] { addSublayer(layer) }
        setLook(color: .ember, speaker: nil, contrast: false)
        show(.resting)
    }

    override init(layer: Any) {
        super.init(layer: layer)
    }
    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func setScale(_ scale: Double) {
        smile.contentsScale = scale
        slash.contentsScale = scale
    }

    func setLook(color: SquareColor, speaker: HexColor?, contrast: Bool) {
        let tones = color.tones
        let tint = speaker.map { contrast ? $0.liftedForHighContrast : $0.liftedForDarkSurface }
        let lightColor = SquareInk.color((tint ?? tones.highlight).rgb)
        let baseColor = SquareInk.color((tint ?? tones.base).rgb)
        for light in eyeLights { light.setColor(lightColor) }
        yawnLight?.setColor(lightColor)
        for light in barLights { light.setColor(baseColor) }
        for light in mouthLights { light.setColor(baseColor) }
        for light in dotLights { light.setColor(baseColor) }
        smile.strokeColor = lightColor
    }

    func show(_ face: SquareFace) {
        looks.opacity = [.resting, .waiting, .speaking].contains(face) ? 1 : 0
        looks.position.y = face == .speaking ? -5 : 0
        bars.opacity = face == .hearing ? 1 : 0
        dots.opacity = face == .thinking ? 1 : 0
        mouth.opacity = face == .speaking ? 1 : 0
        alert.opacity = face == .alert ? 1 : 0
        muted.opacity = face == .muted ? 1 : 0
    }

    func hear(_ level: Double, as face: SquareFace) {
        let time = CACurrentMediaTime()
        if face == .hearing {
            for (index, light) in barLights.enumerated() {
                let step = Double(index)
                let flutter = 0.75 + 0.35 * sin(time * (11 + step * 2.3) + step * 2)
                light.resize(width: 5.2, height: 5 + level * (1 - abs(step - 2) * 0.16) * flutter * 31)
            }
        } else {
            for (index, light) in mouthLights.enumerated() {
                let step = Double(index)
                let flutter = 0.5 + 0.5 * sin(time * (13 + step * 1.7) + step)
                light.resize(width: 2.4, height: 2.6 + level * flutter * 16 * (1 - abs(step - 3) * 0.16))
            }
        }
    }

    func setBlinking(_ plan: SquareBlinkPlan?) {
        blinker.removeAnimation(forKey: "blink")
        guard let plan, plan.duration > 0, plan.values.count > 1 else { return }
        let blink = CAKeyframeAnimation(keyPath: "transform.scale.y")
        blink.values = plan.values.map { NSNumber(value: $0) }
        blink.keyTimes = plan.keyTimes.map { NSNumber(value: $0) }
        blink.duration = plan.duration
        blink.preferredFrameRateRange = SquareView.frameRate
        blinker.add(blink, forKey: "blink")
    }

    func setBouncing(_ bounces: Bool) {
        for (index, dot) in (dots.sublayers ?? []).enumerated() {
            dot.removeAllAnimations()
            guard bounces else { continue }
            let bounce = CAKeyframeAnimation(keyPath: "position.y")
            bounce.values = [0, -5.2, 0, 0]
            bounce.keyTimes = [0, 0.25, 0.5, 1]
            bounce.calculationMode = .cubic
            bounce.duration = 0.9
            bounce.timeOffset = 0.9 - Double(index) * 0.13
            bounce.repeatCount = .infinity
            bounce.preferredFrameRateRange = SquareView.frameRate
            dot.add(bounce, forKey: "bounce")
        }
    }

    private func addDot(_ index: Int) {
        let dot = CALayer()
        dot.position.x = Double(index - 1) * 10.8
        dotLights.append(Light(Self.ember, x: 0, width: 6, height: 6, in: dot))
        dots.addSublayer(dot)
    }

    private func addLines() {
        let arcs = CGMutablePath()
        for x in [-9.9, 9.9] {
            arcs.move(to: CGPoint(x: x - 4.8, y: 2))
            arcs.addQuadCurve(to: CGPoint(x: x + 4.8, y: 2), control: CGPoint(x: x, y: -7))
        }
        smile.path = arcs
        smile.strokeColor = Self.amber
        smile.opacity = 0
        let line = CGMutablePath()
        line.move(to: CGPoint(x: -13, y: 11))
        line.addLine(to: CGPoint(x: 13, y: -11))
        slash.path = line
        slash.strokeColor = Self.coral
        for layer in [smile, slash] {
            layer.fillColor = nil
            layer.lineWidth = 3.2
            layer.lineCap = .round
        }
    }
}
