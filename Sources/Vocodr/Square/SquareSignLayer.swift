import AppKit
import QuartzCore
import VocodrCore

final class SquareSignLayer: CALayer {
    static let baseReach = 226.0
    private static let baseHidden = 38.0
    private static let baseMargin = 13.0
    private static let baseWidestText = baseReach - baseHidden - baseMargin

    private let plate = CALayer()
    private let title = CATextLayer()
    private let detail = CATextLayer()
    private var shown: SquareSign?
    private var opensRight = true
    private var layoutScale = 1.0
    private var isHighContrast = false
    private var renderedScale = 0.0
    private var renderedContrast = false
    private var lastCenter: CGPoint?

    private var widestText: Double { Self.baseWidestText * layoutScale }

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

    func setLayoutScale(_ scale: Double) {
        guard scale != layoutScale else { return }
        layoutScale = scale
        plate.cornerRadius = 13 * scale
        updateBorder()
        if let shown, let lastCenter { write(shown, from: lastCenter) }
    }

    func setContrast(_ contrast: Bool) {
        guard contrast != isHighContrast else { return }
        isHighContrast = contrast
        updateBorder()
        if let shown, let lastCenter { write(shown, from: lastCenter) }
    }

    private func updateBorder() {
        plate.borderWidth = (isHighContrast ? 2.4 : 1.5) * layoutScale
    }

    func show(_ sign: SquareSign?, opensRight: Bool, from center: CGPoint, isStill: Bool) {
        let relayouts = layoutScale != renderedScale || isHighContrast != renderedContrast
        let recenters = lastCenter.map { $0 != center } ?? false
        guard sign != shown || (sign != nil && (opensRight != self.opensRight || relayouts || recenters)) else {
            return
        }
        let unfolds = shown == nil || opensRight != self.opensRight
        shown = sign
        lastCenter = sign == nil ? nil : center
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
        let scale = layoutScale
        let hidden = Self.baseHidden * scale
        let margin = Self.baseMargin * scale
        let color: CGColor =
            switch sign.tint {
            case .ember: SquareInk.color(0xF08A4B)
            case .amber: SquareInk.color(0xF6BD6A)
            case .green: SquareInk.color(0x5FE3A6)
            case .coral: SquareInk.color(0xFF7A5C)
            case .speaker(let hex):
                SquareInk.color((isHighContrast ? hex.liftedForHighContrast : hex.liftedForDarkSurface).rgb)
            }
        let titleSize = set(title, to: sign.title, size: 12 * scale, weight: .semibold, color: color)
        let detailSize = set(
            detail, to: sign.detail ?? "", size: 10 * scale, weight: .regular,
            color: SquareInk.color(0xEFE9DE, alpha: isHighContrast ? 1 : 0.8))
        let width = hidden + max(titleSize.width, detailSize.width) + margin
        let height = max(titleSize.height + detailSize.height + 14 * scale, 36 * scale)
        frame = CGRect(
            x: opensRight ? center.x : center.x - width, y: center.y - height / 2, width: width, height: height)
        plate.borderColor = color
        plate.bounds.size = frame.size
        plate.position = CGPoint(x: width / 2, y: height / 2)
        let left = opensRight ? hidden : margin
        let top = (height - titleSize.height - detailSize.height) / 2
        title.frame = CGRect(origin: CGPoint(x: left, y: top), size: titleSize)
        detail.frame = CGRect(origin: CGPoint(x: left, y: top + titleSize.height), size: detailSize)
        renderedScale = layoutScale
        renderedContrast = isHighContrast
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
            with: CGSize(width: widestText, height: 48 * layoutScale), options: .usesLineFragmentOrigin)
        return CGSize(width: bounds.width.rounded(.up) + 1, height: bounds.height.rounded(.up))
    }
}
