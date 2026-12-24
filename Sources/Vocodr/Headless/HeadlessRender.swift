#if DEBUG
    import AppKit
    import SwiftUI
    import VocodrCore

    @MainActor
    enum Render {
        static func pill(_ delegate: AppDelegate) -> Data? {
            let view =
                PillView(
                    presenter: delegate.pill, dictation: delegate.dictation, voice: delegate.voice,
                    annotation: delegate.annotation, preferences: delegate.preferences
                )
                .environment(\.colorScheme, .dark)
            return image(view, size: CGSize(width: 560, height: 96))
        }

        static func square() -> Data? {
            guard let square = Headless.shared.square else { return nil }
            let view = square.headlessView
            view.draw(contrast: false)
            view.layoutSubtreeIfNeeded()
            return layer(view, size: view.bounds.size)
        }

        static func menu(_ delegate: AppDelegate) -> Data? {
            let view =
                MenuContent(
                    dictation: delegate.dictation, voice: delegate.voice, callMode: delegate.callMode,
                    preferences: delegate.preferences, library: delegate.library, devices: delegate.devices,
                    setup: delegate.setup, updater: delegate.updater
                )
                .environment(\.colorScheme, .dark)
            return image(view, size: CGSize(width: 320, height: 640))
        }

        static func settings(_ delegate: AppDelegate, page: String) -> Data? {
            let view =
                SettingsView(
                    dictation: delegate.dictation, voice: delegate.voice, callMode: delegate.callMode,
                    preferences: delegate.preferences, devices: delegate.devices, microphone: delegate.microphone,
                    loginItem: delegate.loginItem, library: delegate.library, updater: delegate.updater,
                    page: SettingsPage(rawValue: page) ?? .general
                )
                .environment(\.colorScheme, .dark)
            return image(view, size: CGSize(width: 660, height: 520))
        }

        static func setup(_ delegate: AppDelegate) -> Data? {
            let view = SetupView(setup: delegate.setup)
                .environment(\.colorScheme, .dark)
            return image(view, size: CGSize(width: 540, height: 760))
        }

        static func guide(_ delegate: AppDelegate) -> Data? {
            let view = QuickGuideView(preferences: delegate.preferences)
                .environment(\.colorScheme, .dark)
            return image(view, size: CGSize(width: 540, height: 760))
        }

        private static func image<Content: View>(_ view: Content, size: CGSize) -> Data? {
            let renderer = ImageRenderer(content: view)
            renderer.proposedSize = ProposedViewSize(size)
            renderer.scale = 2
            guard let image = renderer.cgImage else { return nil }
            return NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        }

        private static func layer(_ view: NSView, size: CGSize) -> Data? {
            let scale: CGFloat = 2
            let width = max(1, Int((size.width * scale).rounded()))
            let height = max(1, Int((size.height * scale).rounded()))
            guard
                let context = CGContext(
                    data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
                let layer = view.layer
            else { return nil }
            context.scaleBy(x: scale, y: scale)
            layer.render(in: context)
            guard let image = context.makeImage() else { return nil }
            return NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        }
    }
#endif
