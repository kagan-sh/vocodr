import AppKit
import QuartzCore
import VocodrCore

final class SquareView: NSView {
    static let panelSize = NSSize(width: 2 * SquareSignLayer.reach + 8, height: 160)
    static let bodySize = NSSize(width: 61, height: 59)
    static let bottomInset = (panelSize.height - bodySize.height) / 2
    private static let unit = 0.666
    private static let feet = 64.0

    private let sign = SquareSignLayer()
    private let stage = CALayer()
    private let hover = CALayer()
    private let body = CALayer()
    private let head = CALayer()
    private let enamel = CALayer()
    private let dial = CALayer()
    private let litTicks = CAShapeLayer()
    private let pointer = CALayer()
    private let face = SquareFaceLayer()
    private let scanLines = CALayer()
    private let callLight = CALayer()
    private var shown: SquareFace?
    private var pointerFollowsVoice = false
    private var drawn: (scale: Double, contrast: Bool)?

    override var isFlipped: Bool { true }

    init() {
        super.init(frame: NSRect(origin: .zero, size: Self.panelSize))
        wantsLayer = true
        stage.position = CGPoint(x: Self.panelSize.width / 2, y: Self.panelSize.height / 2)
        stage.sublayerTransform = CATransform3DMakeScale(Self.unit, Self.unit, 1)
        body.position.y = Self.feet
        head.position.y = -Self.feet
        for layer in [enamel, scanLines] { layer.bounds.size = SquareInk.size }
        dial.bounds.size = SquareInk.size
        let middle = CGPoint(x: SquareInk.size.width / 2, y: SquareInk.size.height / 2)
        for layer in [litTicks, face, pointer, scanLines] { layer.position = middle }
        litTicks.fillColor = nil
        litTicks.lineCap = .round
        addPointer()
        addCallLight()
        layer?.addSublayer(sign)
        layer?.addSublayer(stage)
        stage.addSublayer(hover)
        hover.addSublayer(body)
        body.addSublayer(head)
        for layer in [enamel, dial, callLight] { head.addSublayer(layer) }
        for layer in [litTicks, face, scanLines, pointer] { dial.addSublayer(layer) }
        play(SquareMotion(holding: .rest))
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        draw(contrast: drawn?.contrast ?? false)
    }

    func draw(contrast: Bool) {
        let scale = window?.backingScaleFactor ?? 2
        guard drawn?.scale != scale || drawn?.contrast != contrast else { return }
        drawn = (scale, contrast)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        enamel.contents = SquareInk.enamel(scale: scale)
        enamel.contentsRect = Self.cell(0)
        dial.contents = SquareInk.dial(scale: scale, tick: contrast ? 8 : 3.4)
        scanLines.contents = SquareInk.scanLines(scale: scale)
        scanLines.isHidden = contrast
        litTicks.contentsScale = scale
        litTicks.lineWidth = contrast ? 5.4 : 3.4
        litTicks.strokeColor = SquareInk.color(contrast ? 0xFFFFFF : 0xFFFBE9)
        face.setScale(scale)
        sign.setScale(scale)
        CATransaction.commit()
    }

    func show(_ shown: SquareFace, inCall: Bool) {
        callLight.opacity = inCall ? 1 : 0
        guard shown != self.shown else { return }
        self.shown = shown
        face.show(shown)
        pointerFollowsVoice = shown == .hearing || shown == .speaking
        if pointerFollowsVoice { pointer.removeAllAnimations() }
        light(shown == .waiting ? 5..<6 : 0..<0)
    }

    func hear(_ loudness: Float, as shown: SquareFace) {
        let level = min(max((Double(loudness) - 0.35) / 0.45, 0), 1)
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.06)
        face.hear(level, as: shown)
        pointer.setValue((level * 2 - 1) * 2.35, forKeyPath: "transform.rotation.z")
        if shown == .hearing { light(0..<Int(level * 10) + 1) }
        CATransaction.commit()
    }

    private func light(_ range: Range<Int>) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        litTicks.path = SquareInk.ticks(range)
        CATransaction.commit()
    }

    func play(_ motion: SquareMotion) {
        let run = { (layer: CALayer, key: String, value: (SquarePose) -> Double) in
            let values = motion.moments.map { value($0.pose) }
            let last = value(motion.end.pose)
            layer.setValue(last, forKeyPath: key)
            layer.removeAnimation(forKey: key)
            guard values.contains(where: { abs($0 - last) > 0.0005 }) else { return }
            let animation = CAKeyframeAnimation(keyPath: key)
            animation.values = values
            animation.duration = motion.duration
            layer.add(animation, forKey: key)
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        run(body, "transform.rotation.z") { $0[.lean] }
        run(body, "transform.scale.x") { 1 + $0[.squash] * 0.6 }
        run(body, "transform.scale.y") { 1 - $0[.squash] }
        run(head, "transform.rotation.z") { $0[.tilt] + $0[.spin] }
        run(head, "transform.translation.y") { $0[.hover] }
        run(dial, "transform.translation.x") { $0[.turn] * 3 }
        run(dial, "transform.translation.y") { $0[.nod] * 2 }
        run(face, "transform.translation.x") { $0[.turn] * 3 + $0[.gazeX] * 4.3 }
        run(face, "transform.translation.y") { $0[.nod] * 3 + $0[.gazeY] * 3.4 + 2 }
        if !pointerFollowsVoice { run(pointer, "transform.rotation.z") { $0[.dial] * 2.35 } }
        run(face.eyes, "transform.scale.y") { $0[.eye] }
        run(face.eyes, "opacity") { 1 - $0[.smile] }
        run(face.smile, "opacity") { $0[.smile] }
        run(face.yawn, "opacity") { $0[.yawn] }
        CATransaction.commit()
    }

    var hovers = false {
        didSet {
            guard hovers != oldValue else { return }
            guard hovers else {
                let y = hover.presentation()?.position.y ?? 0
                hover.removeAllAnimations()
                enamel.removeAllAnimations()
                return ease(hover, from: y)
            }
            let bob = CABasicAnimation(keyPath: "position.y")
            bob.fromValue = 0
            bob.toValue = -6
            bob.duration = 2.8
            bob.autoreverses = true
            bob.repeatCount = .infinity
            bob.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            bob.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
            hover.add(bob, forKey: "bob")
            let ink = CAKeyframeAnimation(keyPath: "contentsRect")
            ink.values = (0..<SquareInk.cells).map(Self.cell)
            ink.calculationMode = .discrete
            ink.duration = 2
            ink.repeatCount = .infinity
            enamel.add(ink, forKey: "ink")
        }
    }

    var blinks = false {
        didSet { if blinks != oldValue { face.setBlinking(blinks) } }
    }

    var bouncesDots = false {
        didSet { if bouncesDots != oldValue { face.setBouncing(bouncesDots) } }
    }

    func show(_ words: SquareSign?, opensRight: Bool) {
        sign.show(
            words, opensRight: opensRight, from: stage.position,
            isStill: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    }

    func fly(side: Double, over duration: Double) {
        let lean = CAKeyframeAnimation(keyPath: "transform.rotation.z")
        lean.values = [0, side * 0.24, side * 0.16, -side * 0.07, 0]
        let hop = CAKeyframeAnimation(keyPath: "position.y")
        hop.values = [0, -16, 0]
        hop.isAdditive = true
        for (animation, key) in [(lean, "lean"), (hop, "hop")] {
            animation.calculationMode = .cubic
            animation.duration = duration
            stage.add(animation, forKey: key)
        }
    }

    private func ease(_ layer: CALayer, from y: Double) {
        let rise = CABasicAnimation(keyPath: "position.y")
        rise.fromValue = y
        rise.duration = 0.4
        rise.timingFunction = CAMediaTimingFunction(controlPoints: 0.16, 1, 0.3, 1)
        layer.add(rise, forKey: "rise")
    }

    private static func cell(_ index: Int) -> CGRect {
        CGRect(x: Double(index) / Double(SquareInk.cells), y: 0, width: 1 / Double(SquareInk.cells), height: 1)
    }

    private func addPointer() {
        let mark = CALayer()
        mark.frame = CGRect(x: -2, y: -31, width: 4, height: 8.5)
        mark.cornerRadius = 2
        mark.backgroundColor = SquareInk.color(0xEFE9DE)
        pointer.addSublayer(mark)
    }

    private func addCallLight() {
        callLight.position = CGPoint(x: 35, y: -33)
        callLight.opacity = 0
        for (radius, color) in [
            (8.0, SquareInk.color(0x34B37E, alpha: 0.3)), (5.6, SquareInk.color(0x0D111C)),
            (3.6, SquareInk.color(0x5FE3A6)),
        ] {
            let ring = CALayer()
            ring.frame = CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2)
            ring.cornerRadius = radius
            ring.backgroundColor = color
            callLight.addSublayer(ring)
        }
    }
}
