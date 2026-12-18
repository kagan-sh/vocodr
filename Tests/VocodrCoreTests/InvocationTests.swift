import Testing
import VocodrCore

struct InvocationTests {
    private func parse(_ arguments: [String], stdin: String? = nil) throws(UsageError) -> Invocation {
        try Invocation.parse(arguments, standardInput: { stdin })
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

    @Test(arguments: [["say", "--tone", "excited", "Hi."], ["say", "--tone"], ["say", "--tone", "Hi."]])
    func refusesAnUnknownOrMissingTone(_ arguments: [String]) {
        #expect(throws: UsageError.self) { try parse(arguments) }
    }

    @Test func helpInsideTextIsSpoken() throws {
        #expect(try parse(["say", "run", "--help"]) == .request(.say(text: "run --help", tone: .normal)))
    }

    @Test(arguments: [
        ([], HelpTopic.root), (["--help"], .root), (["-h"], .root), (["help"], .root),
        (["skill", "--help"], .skill), (["say", "--help"], .say), (["stop", "--help"], .stop),
        (["status", "-h"], .status),
    ])
    func help(_ arguments: [String], _ topic: HelpTopic) throws {
        #expect(try parse(arguments) == .help(topic))
    }

    @Test func skillPrintsWithoutTheApp() throws {
        #expect(try parse(["skill"]) == .skill)
    }

    @Test func stopAndStatus() throws {
        #expect(try parse(["stop"]) == .request(.stop))
        #expect(try parse(["status"]) == .request(.status))
    }

    @Test(arguments: [["stop", "now"], ["status", "--json"], ["speak", "hi"], ["skill", "now"]])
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
    }
}
