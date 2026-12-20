import Foundation
import Testing
import VocodrCore

// Stands in for the app's voice: keeps what it was asked to say instead of speaking it.
private actor FakeVoice {
    private(set) var spoken: [String] = []
    private(set) var spokenRequests: [(text: String, from: String?, color: HexColor?, voice: String?)] = []
    private(set) var exported: [(text: String, tone: Tone, path: String)] = []
    private(set) var stops = 0
    private(set) var dictionary = CustomDictionary()
    private let refusal: String?

    init(refusal: String? = nil) {
        self.refusal = refusal
    }

    func respond(to request: Request) -> Response {
        switch request {
        case .say(let text, _, let from, let color, let voice):
            if let refusal { return .refused(refusal) }
            spoken.append(text)
            spokenRequests.append((text, from, color, voice))
            if voice == "missing-voice" {
                return .notice("Voice 'missing-voice' is not downloaded; spoke with fake instead.")
            }
            return .done
        case .export(let text, let tone, let path):
            if let refusal { return .refused(refusal) }
            exported.append((text, tone, path))
            return .exported(path)
        case .stop:
            stops += 1
            spoken.removeAll()
            return .done
        case .status:
            return .status(VoiceStatus(state: spoken.isEmpty ? .ready : .speaking, voice: "fake", queued: spoken.count))
        case .dictList:
            return .dictionary(dictionary.entries)
        case .dictAdd(let aliases, let replacement):
            do {
                try dictionary.add(aliases: aliases, replacement: replacement)
                return .done
            } catch {
                return .refused(error.message)
            }
        case .dictRemove(let term):
            guard dictionary.remove(term: term) else {
                return .refused("No dictionary entry matched '\(term)'.")
            }
            return .done
        }
    }
}

/// The real `vocodr` binary against a socket server in this process, found through `VOCODR_DATA_DIR`.
struct CLIRoundTripTests {
    private let folder: ScratchFolder

    init() throws {
        folder = try ScratchFolder()
    }

    private func listen(_ voice: FakeVoice) throws {
        try SocketServer.listen(at: folder.url.appending(path: "vocodr.sock").path(percentEncoded: false)) {
            await voice.respond(to: $0)
        }
    }

    private func vocodr(_ arguments: String..., input: String = "") async throws -> Products.Run {
        try await Products.run(
            Products.cli, arguments, input: input,
            environment: ["VOCODR_DATA_DIR": folder.url.path(percentEncoded: false)]
        )
    }

    @Test func saysThenReportsThenStops() async throws {
        let voice = FakeVoice()
        try listen(voice)

        let say = try await vocodr("say", "Done.", "All tests pass.")
        #expect(say.status == 0)
        #expect(say.output.isEmpty)
        #expect(await voice.spoken == ["Done. All tests pass."])

        let status = try await vocodr("status")
        #expect(status.status == 0)
        #expect(status.output == #"{"queued":1,"state":"speaking","voice":"fake"}"# + "\n")

        #expect(try await vocodr("stop").status == 0)
        #expect(await voice.stops == 1)
        #expect(await voice.spoken.isEmpty)
    }

    @Test func sayReadsPipedText() async throws {
        let voice = FakeVoice()
        try listen(voice)
        #expect(try await vocodr("say", input: "  Piped reply.\n").status == 0)
        #expect(await voice.spoken == ["Piped reply."])
    }

    @Test func exportWritesAndPrintsResolvedPath() async throws {
        let voice = FakeVoice()
        try listen(voice)
        let out = folder.url.appending(path: "clip.m4a").path(percentEncoded: false)
        let run = try await vocodr("export", "--out", out, "--tone", "serious", "Hello", "chat.")
        #expect(run.status == 0)
        #expect(run.output == out + "\n")
        let recorded = await voice.exported
        #expect(recorded.count == 1)
        #expect(recorded.first?.text == "Hello chat.")
        #expect(recorded.first?.tone == .serious)
        #expect(recorded.first?.path == out)
    }

    @Test func aRefusalExitsOneWithTheReason() async throws {
        try listen(FakeVoice(refusal: "No voice is downloaded."))
        let run = try await vocodr("say", "Hi.")
        #expect(run.status == 1)
        #expect(run.error == "vocodr: No voice is downloaded.\n")
    }

    @Test(arguments: [
        ["speak", "hi"], ["stop", "now"], ["say"], ["status", "--json"], ["say", "--tone", "excited", "Hi."],
    ])
    func aUsageErrorExitsTwoAndNeverReachesTheApp(_ arguments: [String]) async throws {
        let voice = FakeVoice()
        try listen(voice)
        let run = try await Products.run(
            Products.cli, arguments, environment: ["VOCODR_DATA_DIR": folder.url.path(percentEncoded: false)])
        #expect(run.status == 2)
        #expect(run.error.hasPrefix("vocodr: "))
        #expect(await voice.spoken.isEmpty)
        #expect(await voice.stops == 0)
    }

    @Test func withNoAppAndNoBundleItSaysWhy() async throws {
        let run = try await vocodr("status")
        #expect(run.status == 4)
        #expect(run.error.contains("not inside it"))
    }

    @Test func skillAndHelpNeedNoApp() async throws {
        let skill = try await vocodr("skill")
        #expect(skill.status == 0)
        #expect(skill.output == VoiceSkill.text + "\n")
        let help = try await vocodr("--help")
        #expect(help.status == 0)
        #expect(help.output.contains("vocodr say"))
    }

    @Test func dictRoundTripAddsListsAndRemoves() async throws {
        let voice = FakeVoice()
        try listen(voice)

        let empty = try await vocodr("dict", "list")
        #expect(empty.status == 0)
        #expect(empty.output.isEmpty)

        #expect(try await vocodr("dict", "add", "vocoder, vocal", "Vocodr").status == 0)
        #expect(try await vocodr("dict", "add", "kernel 2", "Caramel-2").status == 0)

        let listed = try await vocodr("dict", "list")
        #expect(listed.status == 0)
        #expect(listed.output == "vocoder, vocal -> Vocodr\nkernel 2 -> Caramel-2\n")

        #expect(try await vocodr("dict", "remove", "vocal").status == 0)
        let afterAlias = try await vocodr("dict", "list")
        #expect(afterAlias.output == "vocoder -> Vocodr\nkernel 2 -> Caramel-2\n")

        #expect(try await vocodr("dict", "remove", "Vocodr").status == 0)
        let afterEntry = try await vocodr("dict", "list")
        #expect(afterEntry.output == "kernel 2 -> Caramel-2\n")

        let missing = try await vocodr("dict", "remove", "unknown")
        #expect(missing.status == 1)
        #expect(missing.error.contains("No dictionary entry matched"))
    }

    @Test func sayPassesIdentityFlagsAndPrintsFallbackNoticeWithoutFailing() async throws {
        let voice = FakeVoice()
        try listen(voice)

        let run = try await vocodr(
            "say", "--from", "Scout", "--color", "#34B37E", "--voice", "missing-voice", "Tests pass.")
        #expect(run.status == 0)
        #expect(run.output.isEmpty)
        #expect(run.error.contains("Voice 'missing-voice' is not downloaded"))

        let recorded = await voice.spokenRequests
        #expect(recorded.count == 1)
        #expect(recorded.first?.text == "Tests pass.")
        #expect(recorded.first?.from == "Scout")
        #expect(recorded.first?.color == HexColor(rgb: 0x34B37E))
        #expect(recorded.first?.voice == "missing-voice")
    }
}
