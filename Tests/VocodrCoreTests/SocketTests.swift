import Foundation
import Testing

@testable import VocodrCore

struct SocketTests {
    private let path = "/tmp/vocodr-test-\(UUID().uuidString.prefix(8)).sock"

    // SocketClient.send blocks in read(); keep it off Swift's cooperative pool so SocketServer's Task
    // handler is never starved on narrow-core CI runners.
    private func send(_ request: Request) async throws -> Response {
        let path = path
        return try await withCheckedThrowingContinuation { done in
            Thread {
                do {
                    done.resume(returning: try SocketClient.send(request, to: path))
                } catch {
                    done.resume(throwing: error)
                }
            }.start()
        }
    }

    @Test func requestAndResponseRoundTrip() async throws {
        defer { unlink(path) }
        try SocketServer.listen(at: path) { request in
            switch request {
            case .say(let text, let tone, _, _, _): .refused("heard \(text) \(tone.rawValue)")
            case .export(_, _, let path): .exported(path)
            case .stop: .done
            case .status: .status(VoiceStatus(state: .speaking, voice: "caramel-2-male", queued: 2))
            case .dictList: .dictionary([DictionaryEntry(aliases: ["vocoder"], replacement: "Vocodr")])
            case .dictAdd, .dictRemove: .done
            }
        }
        #expect(try await send(.stop) == .done)
        #expect(
            try await send(.say(text: "Hi.\nThere", tone: .happy))
                == .refused("heard Hi.\nThere happy"))
        #expect(
            try await send(.status)
                == .status(VoiceStatus(state: .speaking, voice: "caramel-2-male", queued: 2))
        )
        #expect(
            try await send(.dictList)
                == .dictionary([DictionaryEntry(aliases: ["vocoder"], replacement: "Vocodr")])
        )
    }

    @Test func onlyThisUserCanOpenTheSocket() throws {
        defer { unlink(path) }
        try SocketServer.listen(at: path) { _ in .done }
        let mode = try #require(FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? Int)
        #expect(mode == 0o600)
    }

    @Test func noAppMeansNobodyListening() async {
        await #expect(throws: SocketError.nobodyListening) { try await send(.status) }
    }

    @Test func socketErrorsGiveTheirReason() {
        #expect(SocketError.failed("the app sent no answer").localizedDescription == "the app sent no answer")
        #expect(!SocketError.nobodyListening.localizedDescription.contains("nobodyListening"))
    }

    @Test func aSecondServerOnTheSamePathIsRefused() throws {
        defer { unlink(path) }
        try SocketServer.listen(at: path) { _ in .done }
        #expect(throws: SocketError.alreadyListening) { try SocketServer.listen(at: path) { _ in .done } }
    }

    @Test func aStaleSocketFileIsReplaced() async throws {
        defer { unlink(path) }
        FileManager.default.createFile(atPath: path, contents: nil)
        try SocketServer.listen(at: path) { _ in .done }
        #expect(try await send(.stop) == .done)
    }

    @Test func aSilentClientDoesNotHoldUpTheOthers() async throws {
        defer { unlink(path) }
        try SocketServer.listen(at: path) { _ in .done }
        let silent = try UnixSocket.connect(to: path)
        defer { close(silent) }
        let started = ContinuousClock.now
        #expect(try await send(.stop) == .done)
        #expect(ContinuousClock.now - started < .seconds(1))
    }

    @Test func concurrentClientsDoNotStarveTheServer() async throws {
        defer { unlink(path) }
        try SocketServer.listen(at: path) { _ in .done }
        try await withThrowingTaskGroup(of: Response.self) { group in
            for _ in 0..<24 {
                group.addTask { try await send(.stop) }
            }
            for try await response in group {
                #expect(response == .done)
            }
        }
    }
}
