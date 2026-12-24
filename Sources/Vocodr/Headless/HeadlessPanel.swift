#if DEBUG
    import AppKit

    @MainActor
    final class HeadlessPanel: FloatingPanel {
        static var isActive = false
        private var shown = false

        override var isVisible: Bool { shown }
        override var isOnActiveSpace: Bool { true }

        override func orderFrontRegardless() {
            shown = true
            Headless.shared.events.add("panel", ["action": "show"])
        }

        override func orderOut(_ sender: Any?) {
            shown = false
            Headless.shared.events.add("panel", ["action": "hide"])
        }
    }
#endif
