import Foundation
import VocodrCore

/// Sends a request to the running app, starting the app in the background first if it is not running.
enum AppConnection {
    private static let launchTimeout = Duration.seconds(10)

    static func send(_ request: Request) -> Response {
        do {
            return try SocketClient.send(request, to: AppPaths.socket)
        } catch .nobodyListening {
            launchApp()
            let deadline = ContinuousClock.now + launchTimeout
            while ContinuousClock.now < deadline {
                do {
                    return try SocketClient.send(request, to: AppPaths.socket)
                } catch .nobodyListening {
                    Thread.sleep(forTimeInterval: 0.1)
                } catch {
                    fail("the Vocodr app did not answer: \(error.localizedDescription)", code: 4)
                }
            }
            fail(
                "the Vocodr app did not start within 10 seconds. Open \(appPath ?? "Vocodr.app") and try again.",
                code: 4)
        } catch {
            fail("the Vocodr app did not answer: \(error.localizedDescription)", code: 4)
        }
    }

    // The app that holds this binary at Contents/Helpers/vocodr.
    private static var appPath: String? {
        let app = Bundle.main.executableURL?.resolvingSymlinksInPath()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return app?.pathExtension == "app" ? app?.path(percentEncoded: false) : nil
    }

    private static func launchApp() {
        guard let appPath else { fail("the Vocodr app is not running, and this vocodr is not inside it.", code: 4) }
        let open = Process()
        open.executableURL = URL(filePath: "/usr/bin/open")
        open.arguments = ["-g", appPath]
        do {
            try open.run()
            open.waitUntilExit()
        } catch {
            fail("could not start \(appPath): \(error.localizedDescription)", code: 4)
        }
    }
}
