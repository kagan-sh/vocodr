import Testing
import VocodrCore

@MainActor
struct LevelWatchersTests {
    @Test func eachWatcherKeepsReceivingUntilItStops() {
        let watchers = LevelWatchers()
        var first: [Float] = []
        var second: [Float] = []
        let firstID = watchers.add { first.append($0) }
        let secondID = watchers.add { second.append($0) }
        #expect(firstID != secondID)
        #expect(!watchers.isEmpty)

        watchers.deliver(0.25)
        #expect(first == [0.25])
        #expect(second == [0.25])

        #expect(watchers.remove(firstID))
        #expect(!watchers.remove(firstID))
        #expect(!watchers.isEmpty)
        watchers.deliver(0.5)
        #expect(first == [0.25])
        #expect(second == [0.25, 0.5])

        #expect(watchers.remove(secondID))
        #expect(watchers.isEmpty)
        watchers.deliver(0.75)
        #expect(first == [0.25])
        #expect(second == [0.25, 0.5])
    }
}
