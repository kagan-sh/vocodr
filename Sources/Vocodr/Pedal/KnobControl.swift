import AppKit
import SwiftUI
import VocodrCore

/// A chicken-head knob that picks one of `choices`: drag up or down, drag round from the ring, scroll,
/// press the arrow keys, or click for the next. VoiceOver adjusts it like a slider.
struct KnobControl: View {
    let label: String
    let choices: [String]
    @Binding var selection: Int
    var size: CGFloat = 76
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var dragStart: Int?
    @State private var scroll = KnobScroll()
    @State private var hovering = false
    @FocusState private var focused: Bool

    private var dial: KnobDial { KnobDial(count: choices.count) }
    private var value: String { choices.indices.contains(selection) ? choices[selection] : "None" }

    var body: some View {
        VStack(spacing: 6) {
            Silkscreen(text: label)
            knob
            Text(value)
                .font(.system(size: 11, weight: contrast == .increased ? .bold : .semibold))
                .foregroundStyle(Pedal.navy)
                .lineLimit(1)
                .frame(width: size + 30)
                .accessibilityHidden(true)
        }
        .opacity(isEnabled ? 1 : 0.5)
    }

    private var knob: some View {
        let unit = size / (2 * (ChickenHead.tickReach + 3))
        return Canvas { context, canvas in
            ChickenHead.draw(
                in: context, center: CGPoint(x: canvas.width / 2, y: canvas.height / 2), unit: unit,
                ticks: dial.tickAngles, tickOpacity: contrast == .increased ? 1 : 0.9
            )
        }
        .overlay {
            ChickenHeadView(angle: dial.angle(of: selection))
                .frame(width: 2 * ChickenHead.reach * unit, height: 2 * ChickenHead.reach * unit)
                .animation(reduceMotion ? nil : .spring(duration: 0.25, bounce: 0.2), value: selection)
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
        .gesture(drag)
        .onHover { hovering = $0 }
        .background(
            ScrollWheel(isActive: hovering && isEnabled) { delta, precise in
                turn(by: scroll.steps(for: delta, precise: precise))
            }
        )
        .focusable(isEnabled)
        .focused($focused)
        .focusEffectDisabled()
        .overlay {
            if focused {
                Circle().strokeBorder(Pedal.navy, lineWidth: 2).padding(-2)
            }
        }
        .onKeyPress(keys: [.upArrow, .rightArrow, .downArrow, .leftArrow, .space]) { press in
            switch press.key {
            case .upArrow, .rightArrow: turn(by: 1)
            case .downArrow, .leftArrow: turn(by: -1)
            default: select(dial.clicked(selection))
            }
            return .handled
        }
        .accessibilityElement()
        .accessibilityLabel(label.capitalized)
        .accessibilityValue(value)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: turn(by: 1)
            case .decrement: turn(by: -1)
            @unknown default: break
            }
        }
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { gesture in
                let start = dragStart ?? selection
                dragStart = start
                guard hypot(gesture.translation.width, gesture.translation.height) >= KnobDial.clickDistance else {
                    return
                }
                select(dial.dragged(knobDrag(gesture, from: start)))
            }
            .onEnded { gesture in
                select(dial.dragged(knobDrag(gesture, from: dragStart ?? selection)))
                dragStart = nil
            }
    }

    private func knobDrag(_ gesture: DragGesture.Value, from start: Int) -> KnobDrag {
        KnobDrag(
            index: start, start: gesture.startLocation, location: gesture.location,
            center: CGPoint(x: size / 2, y: size / 2),
            capRadius: size / 2 * ChickenHead.baseRadius / ChickenHead.tickReach
        )
    }

    private func turn(by steps: Int) {
        guard steps != 0 else { return }
        select(dial.stepped(selection, by: steps))
    }

    private func select(_ next: Int) {
        guard next != selection else { return }
        selection = next
    }
}

// Scroll wheel and trackpad scrolls over the knob while the pointer is on it. SwiftUI has no
// scroll wheel event on macOS, so a local monitor reads them; it lives only while the pointer is there.
private struct ScrollWheel: NSViewRepresentable {
    let isActive: Bool
    let onScroll: @MainActor (Double, Bool) -> Void

    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ view: NSView, context: Context) {
        context.coordinator.onScroll = onScroll
        context.coordinator.listen(isActive)
    }

    static func dismantleNSView(_ view: NSView, coordinator: Coordinator) {
        coordinator.listen(false)
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    @MainActor
    final class Coordinator {
        var onScroll: @MainActor (Double, Bool) -> Void = { _, _ in }
        private var monitor: Any?

        func listen(_ active: Bool) {
            guard active != (monitor != nil) else { return }
            guard active else {
                monitor.map(NSEvent.removeMonitor)
                monitor = nil
                return
            }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                let delta = event.isDirectionInvertedFromDevice ? -event.scrollingDeltaY : event.scrollingDeltaY
                self?.onScroll(delta, event.hasPreciseScrollingDeltas)
                return nil
            }
        }
    }
}
