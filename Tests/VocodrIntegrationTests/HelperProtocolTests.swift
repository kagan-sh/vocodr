import Foundation
import Testing
import VocodrCore

/// `HelperRequest` lines into a stub helper that speaks Helper/voice.py's protocol, and its frames back
/// through `HelperFrameDecoder`.
struct HelperProtocolTests {
    private func runStub(_ requests: [HelperRequest]) async throws -> [HelperEvent] {
        let stub = try #require(
            Bundle.module.url(forResource: "stub_helper", withExtension: "py", subdirectory: "Fixtures"))
        let input = requests.map { String(decoding: $0.jsonLine, as: UTF8.self) }.joined()
        let run = try await Products.run(
            URL(filePath: "/usr/bin/env"), ["python3", "-I", stub.path(percentEncoded: false)], input: input,
            environment: ["PATH": "/usr/bin:/bin:/opt/homebrew/bin:/usr/local/bin"]
        )
        try #require(run.status == 0, "the stub helper failed: \(run.error)")
        var decoder = HelperFrameDecoder()
        var events: [HelperEvent] = []
        let bytes = run.stdout
        var start = bytes.startIndex
        while start < bytes.endIndex {
            let end = min(start + 5, bytes.endIndex)
            events += decoder.decode(bytes[start..<end])
            start = end
        }
        return events
    }

    @Test func eachLineComesBackAsAudioThenDone() async throws {
        let events = try await runStub([.make(line: 1, text: "Tests pass.", steps: 2, tone: .normal)])
        #expect(
            events == [
                .ready, .audio(line: 1, samples: [5, 5]), .audio(line: 1, samples: [5, 5]), .finished(line: 1),
            ])
    }

    @Test func aCancelDropsTheLinesUpToIt() async throws {
        let events = try await runStub([
            .make(line: 1, text: "One", steps: 1, tone: .normal), .cancel(through: 2),
            .make(line: 2, text: "Two", steps: 1, tone: .normal),
            .make(line: 3, text: "Three", steps: 1, tone: .normal),
        ])
        #expect(
            events == [
                .ready, .audio(line: 1, samples: [3]), .finished(line: 1), .audio(line: 3, samples: [5]),
                .finished(line: 3),
            ])
    }
}
