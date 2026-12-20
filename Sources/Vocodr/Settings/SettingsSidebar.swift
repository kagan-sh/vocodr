import SwiftUI

/// The Settings pages. A native sidebar list always draws its selection in the system accent, so
/// this one draws its own: an ember fill with navy text, and the mode's ink for other rows. Up and
/// down arrows move between pages, and VoiceOver reads each page as a selected or unselected button.
struct SettingsSidebar: View {
    @Binding var page: SettingsPage
    @FocusState private var focused: Bool
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(SettingsPage.allCases) { item in
                Button {
                    page = item
                } label: {
                    row(item)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(item == page ? .isSelected : [])
            }
            Spacer()
        }
        .padding(.horizontal, 10)
        .padding(.top, 8)
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onMoveCommand { direction in
            let pages = SettingsPage.allCases
            guard let index = pages.firstIndex(of: page) else { return }
            switch direction {
            case .up: page = pages[max(index - 1, 0)]
            case .down: page = pages[min(index + 1, pages.count - 1)]
            default: break
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(NightSky(depth: .sidebar))
    }

    private var ink: Color {
        colorScheme == .dark ? Pedal.cream : Pedal.navy
    }

    private func row(_ item: SettingsPage) -> some View {
        let selected = item == page
        return Label(item.title, systemImage: item.symbol)
            .font(.body.weight(selected ? .semibold : .regular))
            .foregroundStyle(selected ? Pedal.navy : ink)
            .labelStyle(SidebarLabelStyle(selected: selected))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Pedal.emberGradient)
                        .overlay {
                            if focused {
                                RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(ink, lineWidth: 1.5)
                            }
                        }
                }
            }
            .contentShape(Rectangle())
    }
}

private struct SidebarLabelStyle: LabelStyle {
    let selected: Bool
    @Environment(\.colorScheme) private var colorScheme

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            configuration.icon
                .foregroundStyle(
                    selected ? Pedal.navy : (colorScheme == .dark ? Pedal.cream : Pedal.navy).opacity(0.7)
                )
                .frame(width: 20)
            configuration.title
        }
    }
}
