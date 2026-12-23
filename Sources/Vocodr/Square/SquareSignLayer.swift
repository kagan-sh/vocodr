import AppKit
import QuartzCore
import VocodrCore

final class SquareSignLayer: CALayer {
    static let reach = 226.0
    private static let hidden = 38.0
    private static let margin = 13.0
    private static let widestText = reach - hidden - margin

    private let plate = CALayer()
    private let title = CATextLayer()
    private let detail = CATextLayer()
    private var shown: SquareSign?
    private var opensRight = true

    override init() {
        super.init()
        masksToBounds = true
        plate.backgroundColor = SquareInk.color(0x0C101B)
        plate.cornerRadius = 13
        plate.borderWidth = 1.5
        for text in [title, detail] {
            text.isWrapped = true
            text.truncationMode = .end
            plate.addSublayer(text)
        }
        addSublayer(plate)
    }

    override init(layer: Any) {
        super.init(layer: layer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func setScale(_ scale: Double) {
        for text in [title, detail] { text.contentsScale = scale }
    }

    func show(_ sign: SquareSign?, opensRight: Bool, from center: CGPoint, isStill: Bool) {
        guard sign != shown || (sign != nil && opensRight != self.opensRight) else { return }
        let unfolds = shown == nil || opensRight != self.opensRight
        shown = sign
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if let sign {
            self.opensRight = opensRight
            if !unfolds, !isStill { slide(0.18) }
            write(sign, from: center)
            if unfolds { plate.position.x = closed }
        }
        CATransaction.commit()
        CATransaction.begin()
        if isStill { CATransaction.setDisableActions(true) } else { slide(0.3) }
        plate.position.x = sign == nil ? closed : bounds.midX
        CATransaction.commit()
    }

    private var closed: Double { bounds.midX + (opensRight ? -bounds.width : bounds.width) }

    private func slide(_ duration: Double) {
        CATransaction.setDisableActions(false)
        CATransaction.setAnimationDuration(duration)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(controlPoints: 0.16, 1, 0.3, 1))
    }

    private func write(_ sign: SquareSign, from center: CGPoint) {
        let color =
            switch sign.tint {
            case .ember: SquareInk.color(0xF08A4B)
            case .amber: SquareInk.color(0xF6BD6A)
            case .green: SquareInk.color(0x5FE3A6)
            case .coral: SquareInk.color(0xFF7A5C)
            }
        let titleSize = set(title, to: sign.title, size: 12, weight: .semibold, color: color)
        let detailSize = set(
            detail, to: sign.detail ?? "", size: 10, weight: .regular, color: SquareInk.color(0xEFE9DE, alpha: 0.8))
        let width = Self.hidden + max(titleSize.width, detailSize.width) + Self.margin
        let height = max(titleSize.height + detailSize.height + 14, 36)
        frame = CGRect(
            x: opensRight ? center.x : center.x - width, y: center.y - height / 2, width: width, height: height)
        plate.borderColor = color
        plate.bounds.size = frame.size
        plate.position = CGPoint(x: width / 2, y: height / 2)
        let left = opensRight ? Self.hidden : Self.margin
        let top = (height - titleSize.height - detailSize.height) / 2
        title.frame = CGRect(origin: CGPoint(x: left, y: top), size: titleSize)
        detail.frame = CGRect(origin: CGPoint(x: left, y: top + titleSize.height), size: detailSize)
    }

    private func set(
        _ layer: CATextLayer, to words: String, size: Double, weight: NSFont.Weight, color: CGColor
    ) -> CGSize {
        let font = NSFont.monospacedSystemFont(ofSize: size, weight: weight)
        layer.string = words
        layer.font = font
        layer.fontSize = size
        layer.foregroundColor = color
        guard !words.isEmpty else { return .zero }
        let bounds = NSAttributedString(string: words, attributes: [.font: font]).boundingRect(
            with: CGSize(width: Self.widestText, height: 48), options: .usesLineFragmentOrigin)
        return CGSize(width: bounds.width.rounded(.up) + 1, height: bounds.height.rounded(.up))
    }
}
