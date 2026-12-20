import Testing
import VocodrCore

struct InvocationTests {
    private func parse(_ arguments: [String], cwd: String = "/tmp/work", stdin: String? = nil) throws(UsageError)
        -> Invocation
    {
        try Invocation.parse(arguments, currentDirectory: cwd, standardInput: { stdin })
    }

    @Test func sayJoinsItsArguments() throws {
        #expect(try parse(["say", "All", "tests", "pass."]) == .request(.say(text: "All tests pass.", tone: .normal)))
    }

    @Test func sayReadsStandardInputWithoutArguments() throws {
        #expect(try parse(["say"], stdin: "Piped text.\n") == .request(.say(text: "Piped text.", tone: .normal)))
    }

    @Test func anArgumentWinsOverStandardInput() throws {
        #expect(try parse(["say", "Typed."], stdin: "Piped.") == .request(.say(text: "Typed.", tone: .normal)))
    }

    @Test(arguments: [nil, "", "  \n"])
    func sayWithNothingIsAUsageError(_ stdin: String?) {
        #expect(throws: UsageError.self) { try parse(["say"], stdin: stdin) }
    }

    @Test func sayTakesAToneBeforeItsText() throws {
        #expect(
            try parse(["say", "--tone", "serious", "It", "failed."])
                == .request(.say(text: "It failed.", tone: .serious)))
    }

    @Test func aToneWorksWithStandardInput() throws {
        #expect(
            try parse(["say", "--tone", "happy"], stdin: "All green.")
                == .request(.say(text: "All green.", tone: .happy)))
    }

    @Test func aToneAfterTheTextIsStillTheTone() throws {
        #expect(
            try parse(["say", "It failed.", "--tone", "serious"]) == .request(.say(text: "It failed.", tone: .serious)))
    }

    @Test func saySupportsIdentityColorVoiceAndLiteralSeparator() throws {
        #expect(
            try parse([
                "say", "--from", "Scout", "--color", "#34B37E", "--voice", "caramel-2-female", "--tone", "happy",
                "--", "--from", "literal",
            ])
                == .request(
                    .say(
                        text: "--from literal", tone: .happy, from: "Scout", color: HexColor(rgb: 0x34B37E),
                        voice: "caramel-2-female")))
    }

    @Test(arguments: [
        ["say", "--tone", "excited", "Hi."], ["say", "--tone"], ["say", "--tone", "Hi."],
        ["say", "--from"], ["say", "--from", "  ", "Hi."], ["say", "--from", "A", "--from", "B", "Hi."],
        ["say", "--color"], ["say", "--color", "not-hex", "Hi."],
        ["say", "--color", "#112233", "--color", "#445566", "Hi."],
        ["say", "--voice"], ["say", "--voice", "  ", "Hi."],
        ["say", "--voice", "a", "--voice", "b", "Hi."],
    ])
    func refusesInvalidSayFlags(_ arguments: [String]) {
        #expect(throws: UsageError.self) { try parse(arguments) }
    }

    @Test func helpInsideTextIsSpoken() throws {
        #expect(try parse(["say", "run", "--help"]) == .request(.say(text: "run --help", tone: .normal)))
    }

    @Test(arguments: [
        ([], HelpTopic.root), (["--help"], .root), (["-h"], .root), (["help"], .root),
        (["skill", "--help"], .skill), (["say", "--help"], .say), (["export", "--help"], .export),
        (["stop", "--help"], .stop), (["status", "-h"], .status),
        (["dict"], .dict), (["dict", "--help"], .dict), (["dict", "add", "-h"], .dict),
    ])
    func help(_ arguments: [String], _ topic: HelpTopic) throws {
        #expect(try parse(arguments) == .help(topic))
    }

    @Test func exportResolvesPathAndSupportsShortFlagAndStdin() throws {
        #expect(
            try parse(["export", "--out", "clip.m4a", "--tone", "happy", "Hello", "there."], cwd: "/tmp/work")
                == .request(.export(text: "Hello there.", tone: .happy, path: "/tmp/work/clip.m4a")))
        #expect(
            try parse(["export", "-o", "/tmp/abs.wav"], stdin: "  From pipe.\n")
                == .request(.export(text: "From pipe.", tone: .normal, path: "/tmp/abs.wav")))
        #expect(
            try parse(["export", "-o", "clip.m4a", "--", "--tone", "literal"], cwd: "/tmp/work")
                == .request(.export(text: "--tone literal", tone: .normal, path: "/tmp/work/clip.m4a")))
    }

    @Test(arguments: [
        ["export", "Hi."], ["export", "--out"], ["export", "-o", ""], ["export", "-o", "  "],
        ["export", "-o", "clip.m4a"], ["export", "-o", "clip.mp3", "Hi."],
        ["export", "-o", "a.m4a", "-o", "b.m4a", "Hi."],
        ["export", "--out", "--tone", "happy", "Hi."],
        ["export", "-o", "clip.m4a", "--tone", "excited", "Hi."],
    ])
    func exportRejectsInvalidUsage(_ arguments: [String]) {
        #expect(throws: UsageError.self) { try parse(arguments) }
    }

    @Test func skillPrintsWithoutTheApp() throws {
        #expect(try parse(["skill"]) == .skill)
    }

    @Test func stopAndStatus() throws {
        #expect(try parse(["stop"]) == .request(.stop))
        #expect(try parse(["status"]) == .request(.status))
    }

    @Test func dictSubcommands() throws {
        #expect(try parse(["dict", "list"]) == .request(.dictList))
        #expect(
            try parse(["dict", "add", "vocoder, vocal", "Vocodr"])
                == .request(.dictAdd(aliases: ["vocoder", "vocal"], replacement: "Vocodr")))
        #expect(try parse(["dict", "remove", "Vocodr"]) == .request(.dictRemove(term: "Vocodr")))
    }

    @Test(arguments: [
        ["stop", "now"], ["status", "--json"], ["speak", "hi"], ["skill", "now"],
        ["dict", "list", "extra"], ["dict", "add", "only-one"], ["dict", "add", "a", "b", "c"],
        ["dict", "add", " , ", "Vocodr"], ["dict", "add", "vocoder", "  "],
        ["dict", "remove"], ["dict", "remove", "   "], ["dict", "remove", "a", "b"],
        ["dict", "unknown"],
    ])
    func rejects(_ arguments: [String]) {
        #expect(throws: UsageError.self) { try parse(arguments) }
    }
}

struct SayRequestTests {
    @Test func trimsTheText() {
        #expect(Request.say("  Done.\n", tone: .normal) == .say(text: "Done.", tone: .normal))
    }

    @Test(arguments: ["", " ", "\n\t "])
    func refusesBlankText(_ text: String) {
        #expect(Request.say(text, tone: .happy) == nil)
        #expect(Request.export(text, tone: .happy, to: "/tmp/out.m4a") == nil)
    }

    @Test func exportTrimsAndSetsLongerTimeout() {
        let req = Request.export("  Hi.\n", tone: .serious, to: " /tmp/out.m4a ")
        #expect(req == .export(text: "Hi.", tone: .serious, path: "/tmp/out.m4a"))
        #expect(req?.timeoutSeconds == 60)
        #expect(Request.say(text: "Hi.", tone: .normal).timeoutSeconds == 5)
        #expect(Request.export("Hi.", tone: .normal, to: "   ") == nil)
    }
}
