import Testing

@testable import VocodrCore

struct ModelFetchErrorTests {
    @Test(arguments: [(429, true), (500, true), (503, true), (404, false), (403, false)])
    func aBusyServerIsTriedAgain(_ status: Int, _ passing: Bool) {
        #expect(ModelFetchError.http(status, "f").isPassing == passing)
    }

    @Test func aBadChecksumIsNotTriedAgain() {
        #expect(!ModelFetchError.badHash("f").isPassing)
    }
}
