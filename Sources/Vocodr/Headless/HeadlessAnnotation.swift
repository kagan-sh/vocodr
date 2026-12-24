#if DEBUG
    import AppKit
    import CoreGraphics
    import VocodrCore

    @MainActor
    final class HeadlessAnnotationSurface: AnnotationSurface {
        private let events: HeadlessEvents
        private var sample: (() -> Int)?
        private var stroke: ((FinishedStroke) -> Void)?

        init(events: HeadlessEvents) {
            self.events = events
        }

        func hasPermission() -> Bool { true }

        func requestPermission() -> Bool {
            events.add("screenAccess", ["requested": true])
            return true
        }

        func panels(
            onSample: @escaping () -> Int, onStroke: @escaping (FinishedStroke) -> Void
        ) -> [any AnnotationCanvas] {
            sample = onSample
            stroke = onStroke
            events.add("panels", ["shown": true])
            return []
        }

        func capture(
            display: CGDirectDisplayID, crop: AnnotationCrop, stroke: FinishedStroke, number: Int, url: URL
        ) async throws {
            try AnnotationPhotos.prepare(AppPaths.photos)
            let png =
                Data(
                    base64Encoded:
                        "iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAYAAABytg0kAAAAEUlEQVR4nGMw2Vz3H4QZYAwAUcoJkWpeBywAAAAASUVORK5CYII="
                ) ?? Data()
            try AnnotationPhotos.write(png, to: url)
            events.add(
                "photo", ["number": number, "path": url.path(percentEncoded: false), "sample": stroke.sample])
        }

        func addStroke(isClick: Bool) -> Int? {
            guard let sample, let stroke else { return nil }
            let count = sample()
            let end = isClick ? CGPoint(x: 103, y: 102) : CGPoint(x: 140, y: 140)
            stroke(
                FinishedStroke(
                    id: UUID(), points: [CGPoint(x: 100, y: 100), end],
                    display: CGRect(x: 0, y: 0, width: 1440, height: 900), displayID: 1, scale: 2, sample: count))
            return count
        }
    }
#endif
