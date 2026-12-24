import AppKit
import QuartzCore
import VocodrCore

final class SquareView: NSView {
    private static let regularPanelWidth = 2 * SquareSignLayer.baseReach + 8
    private static let regularPanelHeight = 160.0
    private static let unit = 0.666
    private static let regularFeet = 64.0
    nonisolated static let frameRate = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
    private(set) var size = SquareSize.regular
    private(set) var color = SquareColor.ember
    var signReach: Double { SquareSignLayer.baseReach * size.scale }
    var bodySize: NSSize { size.bodySize }
    var panelSize: NSSize {
        NSSize(width: Self.regularPanelWidth * size.scale, height: Self.regularPanelHeight * size.scale)
    }
    var bottomInset: Double { Double(panelSize.height - bodySize.height) / 2 }
    private let sign = SquareSignLayer()
    private let stage = CALayer()
    let hover = CALayer()
    let flight = CALayer()
    private let body = CALayer()
    let headOffset = CALayer()
    private let head = CALayer()
    let dialOffset = CALayer()
    private let dial = CALayer()
    let enamel = CALayer()
    private let litTicks = CAShapeLayer()
    private let pointer = CALayer()
    let face = SquareFaceLayer()
    private let scanLines = CALayer()
    private let callLight = CALayer()
    private var shown: SquareFace?
    private var speakerTint: HexColor?
    private var pointerFollowsVoice = false
    private var drawn: (scale: Double, contrast: Bool, color: SquareColor)?
    private var signShown: (sign: SquareSign?, opensRight: Bool)?
    override var isFlipped: Bool { true }

    init() {
        super.init(
            frame: NSRect(
                origin: .zero,
                size: NSSize(
                    width: Self.regularPanelWidth * SquareSize.regular.scale,
                    height: Self.regularPanelHeight * SquareSize.regular.scale)))
        wantsLayer = true
        stage.position = CGPoint(x: panelSize.width / 2, y: panelSize.height / 2)
        stage.sublayerTransform = CATransform3DMakeScale(Self.unit, Self.unit, 1)
        body.position.y = Self.regularFeet
        headOffset.position.y = -Self.regularFeet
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
        hover.addSublayer(flight)
        flight.addSublayer(body)
        body.addSublayer(headOffset)
        headOffset.addSublayer(head)
        for layer in [enamel, dialOffset, callLight] { head.addSublayer(layer) }
        dialOffset.addSublayer(dial)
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

    func setLook(color: SquareColor, size: SquareSize) {
        guard color != self.color || size != self.size else { return }
        let resized = size != self.size
        self.color = color
        self.size = size
        if resized {
            frame = NSRect(origin: frame.origin, size: panelSize)
            stage.position = CGPoint(x: panelSize.width / 2, y: panelSize.height / 2)
            stage.sublayerTransform = CATransform3DMakeScale(Self.unit * size.scale, Self.unit * size.scale, 1)
            sign.setLayoutScale(size.scale)
        }
        draw(contrast: drawn?.contrast ?? false)
        if let signShown {
            sign.show(signShown.sign, opensRight: signShown.opensRight, from: stage.position, isStill: true)
        }
    }

    func draw(contrast: Bool) {
        let scale = window?.backingScaleFactor ?? 2
        guard drawn?.scale != scale || drawn?.contrast != contrast || drawn?.color != color else { return }
        drawn = (scale, contrast, color)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        enamel.contents = SquareInk.enamel(scale: scale, color: color)
        enamel.contentsRect = Self.cell(0)
        dial.contents = SquareInk.dial(scale: scale, tick: contrast ? 8 : 3.4)
        scanLines.contents = SquareInk.scanLines(scale: scale)
        scanLines.isHidden = contrast
        litTicks.contentsScale = scale
        litTicks.lineWidth = contrast ? 5.4 : 3.4
        litTicks.strokeColor = SquareInk.color(contrast ? 0xFFFFFF : 0xFFFBE9)
        face.setScale(scale)
        face.setLook(color: color, speaker: speakerTint, contrast: contrast)
        sign.setScale(scale)
        sign.setLayoutScale(size.scale)
        sign.setContrast(contrast)
        CATransaction.commit()
    }

    func show(_ shown: SquareFace, inCall: Bool, speaker: HexColor?) {
        callLight.opacity = inCall ? 1 : 0
        if speaker != speakerTint {
            speakerTint = speaker
            face.setLook(color: color, speaker: speaker, contrast: drawn?.contrast ?? false)
        }
        guard shown != self.shown else { return }
        self.shown = shown
        face.show(shown)
        pointerFollowsVoice = shown == .hearing || shown == .speaking
        if pointerFollowsVoice { pointer.removeAllAnimations() }
        light(shown == .waiting ? 5..<6 : 0..<0)
    }

    func hear(_ level: Double, as shown: SquareFace) {
        let value = min(max(level, 0), 1)
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.06)
        face.hear(value, as: shown)
        pointer.setValue((value * 2 - 1) * 2.35, forKeyPath: "transform.rotation.z")
        if shown == .hearing { light(0..<Int(value * 10) + 1) }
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
            animation.preferredFrameRateRange = Self.frameRate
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

    var bouncesDots = false {
        didSet { if bouncesDots != oldValue { face.setBouncing(bouncesDots) } }
    }

    func show(_ words: SquareSign?, opensRight: Bool) {
        signShown = (words, opensRight)
        sign.show(
            words, opensRight: opensRight, from: stage.position,
            isStill: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    }

    static func cell(_ index: Int) -> CGRect {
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
    #if DEBUG
        var headlessSpeaker: HexColor? { speakerTint }
    #endif
}
