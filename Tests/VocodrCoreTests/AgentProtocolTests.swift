import Foundation
import Testing
import VocodrCore

struct AgentProtocolTests {
    @Test(arguments: [
        (#"{"say":{"text":"Done.","tone":"normal"}}"#, Request.say(text: "Done.", tone: .normal)),
        (#"{"say":{"text":"It failed.","tone":"serious"}}"#, .say(text: "It failed.", tone: .serious)),
        (
            #"{"export":{"path":"/tmp/out.m4a","text":"Done.","tone":"happy"}}"#,
            .export(text: "Done.", tone: .happy, path: "/tmp/out.m4a")
        ),
        (#"{"stop":{}}"#, .stop),
        (#"{"status":{}}"#, .status),
    ])
    func requestWireFormat(_ json: String, _ request: Request) throws {
        #expect(try JSONDecoder().decode(Request.self, from: Data(json.utf8)) == request)
        #expect(try JSONDecoder().decode(Request.self, from: JSONEncoder().encode(request)) == request)
    }

    @Test(arguments: [
        (#"{"done":{}}"#, Response.done),
        (#"{"exported":{"_0":"/tmp/out.m4a"}}"#, .exported("/tmp/out.m4a")),
        (#"{"refused":{"_0":"No voice."}}"#, .refused("No voice.")),
        (
            #"{"status":{"_0":{"state":"speaking","voice":"kokoro","queued":2}}}"#,
            .status(VoiceStatus(state: .speaking, voice: "kokoro", queued: 2))
        ),
    ])
    func responseWireFormat(_ json: String, _ response: Response) throws {
        #expect(try JSONDecoder().decode(Response.self, from: Data(json.utf8)) == response)
        #expect(try JSONDecoder().decode(Response.self, from: JSONEncoder().encode(response)) == response)
    }

    @Test func anUnknownStateIsRefused() {
        let json = #"{"status":{"_0":{"state":"dreaming","voice":"none","queued":0}}}"#
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(Response.self, from: Data(json.utf8)) }
    }
}

struct HelperRequestTests {
    @Test(arguments: [
        (
            HelperRequest.make(line: 3, text: "Hi \"there\".", steps: 12, tone: .thinking),
            #"{"id":3,"steps":12,"text":"Hi \"there\".","tone":"thinking"}"#
        ),
        (
            HelperRequest.make(line: 4, text: "Done.", steps: 12, tone: .happy, speaker: "female"),
            #"{"id":4,"speaker":"female","steps":12,"text":"Done.","tone":"happy"}"#
        ),
        (.cancel(through: 7), #"{"cancel":7}"#),
    ])
    func oneJSONObjectPerLine(_ request: HelperRequest, _ json: String) {
        #expect(String(decoding: request.jsonLine, as: UTF8.self) == json + "\n")
    }
}

struct StatusTests {
    @Test(arguments: [
        (Status.loading, false), (.ready, false), (.starting, true), (.recording, true), (.transcribing, false),
        (.notice("n"), false), (.failed("f"), false),
    ])
    func listensFromPressToRelease(_ status: Status, _ listening: Bool) {
        #expect(status.isListening == listening)
    }

    @Test(arguments: [
        (Status.notice("Copied instead."), "Copied instead."), (.failed("No microphone."), "No microphone."),
    ])
    func aMessageIsShownAsIs(_ status: Status, _ text: String) {
        #expect(status.text == text)
    }

    @Test(arguments: [
        (String?.none, false, Status.loading),
        ("No hearing model.", false, .failed("No hearing model.")),
        ("No hearing model.", true, .ready),
        (nil, true, .ready),
    ])
    func aNoticeGivesWayToTheFailureItCoveredUntilAModelLoads(
        _ failure: String?, _ modelLoaded: Bool, _ expected: Status
    ) {
        #expect(Status.afterNotice(covering: failure, modelLoaded: modelLoaded) == expected)
    }

    @Test(arguments: [
        (Status.loading, Status.ready),
        (.failed("Parakeet did not load"), .ready),
        (.failed("F18 is taken"), .failed("F18 is taken")),
        (.recording, .recording),
    ])
    func aLoadedModelClearsEveryFailureButATakenShortcut(_ status: Status, _ expected: Status) {
        #expect(status.afterLoading(shortcutProblem: "F18 is taken") == expected)
    }
}

struct PaceTests {
    @Test func choicesRunFromSlowestToQuickest() {
        let rates = Pace.allCases.map(\.rawValue)
        #expect(rates == rates.sorted())
        #expect(Pace.normal.rawValue == 1)
    }

    @Test func everyChoiceHasItsOwnLabel() {
        #expect(Set(Pace.allCases.map(\.label)).count == Pace.allCases.count)
    }

    @Test(arguments: Pace.allCases)
    func eachRateIsItsOwnNearestChoice(_ pace: Pace) {
        #expect(Pace(nearest: pace.rawValue) == pace)
    }
}
