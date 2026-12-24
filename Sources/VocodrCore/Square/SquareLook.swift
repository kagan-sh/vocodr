import CoreGraphics
import Foundation

public enum SquareColor: String, CaseIterable, Sendable {
    public struct Tones: Equatable, Sendable {
        public let base: HexColor
        public let highlight: HexColor
        public let engrave: HexColor

        public init(base: HexColor, highlight: HexColor, engrave: HexColor) {
            self.base = base
            self.highlight = highlight
            self.engrave = engrave
        }
    }

    case ember, jade, sapphire, gold, violet, rose

    public var title: String {
        switch self {
        case .ember: "Ember"
        case .jade: "Jade"
        case .sapphire: "Sapphire"
        case .gold: "Gold"
        case .violet: "Violet"
        case .rose: "Rose"
        }
    }

    public var tones: Tones {
        switch self {
        case .ember:
            Tones(
                base: HexColor(rgb: 0xE57D3E), highlight: HexColor(rgb: 0xF6AD6B),
                engrave: HexColor(rgb: 0x7D2F10))
        case .jade:
            Tones(
                base: HexColor(rgb: 0x34B37E), highlight: HexColor(rgb: 0x7FDDB3),
                engrave: HexColor(rgb: 0x155846))
        case .sapphire:
            Tones(
                base: HexColor(rgb: 0x5B9BF0), highlight: HexColor(rgb: 0xA6CCFA),
                engrave: HexColor(rgb: 0x234C8A))
        case .gold:
            Tones(
                base: HexColor(rgb: 0xD9A441), highlight: HexColor(rgb: 0xF4D589),
                engrave: HexColor(rgb: 0x73500F))
        case .violet:
            Tones(
                base: HexColor(rgb: 0x9B7BF0), highlight: HexColor(rgb: 0xCBB9FA),
                engrave: HexColor(rgb: 0x46308C))
        case .rose:
            Tones(
                base: HexColor(rgb: 0xE06C88), highlight: HexColor(rgb: 0xF6ABC0),
                engrave: HexColor(rgb: 0x7C2A40))
        }
    }
}

public enum SquareSize: String, CaseIterable, Sendable {
    case small, regular, large

    public static let regularBody = CGSize(width: 61, height: 59)

    public var title: String {
        switch self {
        case .small: "Small"
        case .regular: "Regular"
        case .large: "Large"
        }
    }

    public var scale: Double {
        switch self {
        case .small: 0.8
        case .regular: 1
        case .large: 1.25
        }
    }

    public var bodySize: CGSize {
        CGSize(width: Self.regularBody.width * scale, height: Self.regularBody.height * scale)
    }

    public static func scale(for size: CGSize) -> Double {
        Double(size.height) / Double(regularBody.height)
    }
}
