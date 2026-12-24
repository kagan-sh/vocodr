import AppKit
import QuartzCore
import VocodrCore

extension SquareView {
    func setBreath(_ breath: SquareBreath?) {
        let current = hover.presentation()?.position.y ?? hover.position.y
        hover.removeAnimation(forKey: "breath")
        hover.removeAnimation(forKey: "breathRamp")
        guard let breath else {
            enamel.removeAnimation(forKey: "ink")
            if abs(current) > 0.05 { rampBreath(from: current, to: 0, duration: 0.4) }
            return
        }
        let delay = abs(current) > 0.05 ? 0.2 : 0
        if delay > 0 { rampBreath(from: current, to: 0, duration: delay) }
        let bob = CAKeyframeAnimation(keyPath: "position.y")
        bob.values = breath.values.map { NSNumber(value: $0) }
        bob.keyTimes = breath.keyTimes.map { NSNumber(value: $0) }
        bob.duration = breath.period
        bob.repeatCount = .infinity
        let ease = CAMediaTimingFunction(name: .easeInEaseOut)
        bob.timingFunctions = [ease, ease]
        bob.preferredFrameRateRange = Self.frameRate
        bob.beginTime = hover.convertTime(CACurrentMediaTime(), from: nil) + delay
        hover.add(bob, forKey: "breath")
        if enamel.animation(forKey: "ink") == nil {
            let ink = CAKeyframeAnimation(keyPath: "contentsRect")
            ink.values = (0..<SquareInk.cells).map(Self.cell)
            ink.calculationMode = .discrete
            ink.duration = 2
            ink.repeatCount = .infinity
            ink.preferredFrameRateRange = Self.frameRate
            enamel.add(ink, forKey: "ink")
        }
    }

    func stopOverlays() {
        for layer in [hover, flight, headOffset, dialOffset] {
            layer.removeAllAnimations()
            layer.transform = CATransform3DIdentity
        }
        hover.position.y = 0
        flight.position.y = 0
        enamel.removeAnimation(forKey: "ink")
        face.setBlinking(nil)
    }

    func nod(_ strength: Double) {
        let amount = min(max(strength, 0), 1)
        voice([0, 3.2 * amount, 0], [0, 0.35, 1], 0.42)
    }

    func beat(_ strength: Double) {
        let amount = min(max(strength, 0), 1)
        voice([0, 2.4 * amount, -0.5 * amount, 0], [0, 0.28, 0.6, 1], 0.26)
    }

    private func voice(_ values: [Double], _ times: [Double], _ duration: Double) {
        keyframes(
            headOffset, "transform.translation.y", key: "voice", values: values, times: times, duration: duration,
            cubic: true)
    }

    func glance(_ side: Double) {
        let direction = side < 0 ? -1.0 : 1.0
        keyframes(
            dialOffset, "transform.translation.x", key: "glance", values: [0, 7.5 * direction, 6.5 * direction, 0],
            times: [0, 0.3, 0.62, 1], duration: 0.85, cubic: true)
    }

    func turn(_ angle: Double, over duration: Double) {
        let current = (hover.presentation()?.value(forKeyPath: "transform.rotation.z") as? Double) ?? 0
        hover.setValue(angle, forKeyPath: "transform.rotation.z")
        hover.removeAnimation(forKey: "drag")
        let anim = CABasicAnimation(keyPath: "transform.rotation.z")
        anim.fromValue = current
        anim.toValue = angle
        anim.duration = duration
        if duration > 0.2 {
            anim.timingFunction = CAMediaTimingFunction(controlPoints: 0.16, 1, 0.3, 1)
        }
        hover.add(anim, forKey: "drag")
    }

    func drop(from lean: Double) {
        let steady = SquareDrag.steady(from: lean)
        hover.setValue(0, forKeyPath: "transform.rotation.z")
        keyframes(
            hover, "transform.rotation.z", key: "drag", values: steady.values, times: steady.keyTimes,
            duration: steady.duration)
    }

    func fly(_ plan: (weight: SquareMotion, look: SquareMotion)) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        flight.removeAllAnimations()
        headOffset.removeAnimation(forKey: "look")
        dialOffset.removeAnimation(forKey: "look")
        let weight = plan.weight
        add(weight, on: flight, keyPath: "position.y", key: "travelY") { $0[.hover] }
        add(weight, on: flight, keyPath: "transform.rotation.z", key: "travelLean") { $0[.lean] }
        add(weight, on: flight, keyPath: "transform.scale.x", key: "travelScaleX") { 1 + $0[.squash] * 0.6 }
        add(weight, on: flight, keyPath: "transform.scale.y", key: "travelScaleY") { 1 - $0[.squash] }
        add(plan.look, on: headOffset, keyPath: "transform.rotation.z", key: "look") { $0[.turn] * 0.28 }
        add(plan.look, on: dialOffset, keyPath: "transform.translation.x", key: "look") { $0[.gazeX] * 7.5 }
        CATransaction.commit()
    }

    private func rampBreath(from: Double, to: Double, duration: Double) {
        let ramp = CABasicAnimation(keyPath: "position.y")
        ramp.fromValue = from
        ramp.toValue = to
        ramp.duration = duration
        ramp.timingFunction = CAMediaTimingFunction(controlPoints: 0.16, 1, 0.3, 1)
        hover.add(ramp, forKey: "breathRamp")
    }

    private func keyframes(
        _ layer: CALayer, _ keyPath: String, key: String, values: [Double], times: [Double]?,
        duration: Double, cubic: Bool = false
    ) {
        layer.removeAnimation(forKey: key)
        let animation = CAKeyframeAnimation(keyPath: keyPath)
        animation.values = values.map { NSNumber(value: $0) }
        if let times { animation.keyTimes = times.map { NSNumber(value: $0) } }
        animation.duration = duration
        if cubic { animation.calculationMode = .cubic }
        layer.add(animation, forKey: key)
    }

    private func add(
        _ motion: SquareMotion, on layer: CALayer, keyPath: String, key: String, value: (SquarePose) -> Double
    ) {
        let values = motion.moments.map { value($0.pose) }
        let last = value(motion.end.pose)
        guard values.contains(where: { abs($0 - last) > 0.0005 }) else { return }
        keyframes(layer, keyPath, key: key, values: values, times: nil, duration: motion.duration)
    }
}
