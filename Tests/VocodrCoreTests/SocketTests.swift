import Foundation
import Testing

@testable import VocodrCore

struct SocketTests {
    private let path = "/tmp/vocodr-test-\(UUID().uuidString.prefix(8)).sock"

    @Test func requestAndResponseRoundTrip() throws {
        defer { unlink(path) }
        try SocketServer.listen(at: path) { request in
            switch request {
            case .say(let text, let tone): .refused("heard \(text) \(tone.rawValue)")
            case .stop: .done
            case .status: .status(VoiceStatus(state: .speaking, voice: "caramel-2-male", queued: 2))
            }
        }
        #expect(try SocketClient.send(.stop, to: path) == .done)
        #expect(
            try SocketClient.send(.say(text: "Hi.\nThere", tone: .happy), to: path)
                == .refused("heard Hi.\nThere happy"))
        #expect(
            try SocketClient.send(.status, to: path)
                == .status(VoiceStatus(state: .speaking, voice: "caramel-2-male", queued: 2))
        )
    }

    @Test func onlyThisUserCanOpenTheSocket() throws {
        defer { unlink(path) }
        try SocketServer.listen(at: path) { _ in .done }
        let mode = try #require(FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? Int)
        #expect(mode == 0o600)
    }

    @Test func noAppMeansNobodyListening() {
        #expect(throws: SocketError.nobodyListening) { try SocketClient.send(.status, to: path) }
    }

    @Test func aSecondServerOnTheSamePathIsRefused() throws {
        defer { unlink(path) }
        try SocketServer.listen(at: path) { _ in .done }
        #expect(throws: SocketError.alreadyListening) { try SocketServer.listen(at: path) { _ in .done } }
    }

    @Test func aStaleSocketFileIsReplaced() throws {
        defer { unlink(path) }
        FileManager.default.createFile(atPath: path, contents: nil)
        try SocketServer.listen(at: path) { _ in .done }
        #expect(try SocketClient.send(.stop, to: path) == .done)
    }

    @Test func aSilentClientDoesNotHoldUpTheOthers() throws {
        defer { unlink(path) }
        try SocketServer.listen(at: path) { _ in .done }
        let silent = try UnixSocket.connect(to: path)
        defer { close(silent) }
        let started = ContinuousClock.now
        #expect(try SocketClient.send(.stop, to: path) == .done)
        #expect(ContinuousClock.now - started < .seconds(1))
    }
}
