import SwiftUI

struct AnnotationBadge: View {
    enum Style {
        case chip
        case badge
    }

    let label: String
    var systemImage: String?
    var style = Style.badge

    var body: some View {
        Group {
            if let systemImage {
                Label(label, systemImage: systemImage)
            } else {
                Text(label)
            }
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(Pedal.cream)
        .padding(.horizontal, style == .chip ? 7 : 6)
        .padding(.vertical, style == .chip ? 3 : 2)
        .background {
            if style == .chip {
                Capsule().fill(Pedal.navy)
            } else {
                Capsule().fill(.white.opacity(0.12))
            }
        }
        .fixedSize()
    }
}
