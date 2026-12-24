import CoreGraphics
import Testing
import VocodrCore

struct SquareTests {
    @Test(arguments: [
        (Pill.idle, SquareFace.resting), (.listening(.dub), .hearing),
        (.working(.text), .thinking),
        (.speaking(SpeakingState()), .speaking), (.sending(2), .alert),
        (.message("No mic."), .alert),
        (.call(.listening), .waiting), (.call(.capturing), .hearing),
        (.call(.thinking), .thinking),
        (.call(.speaking), .speaking), (.call(.muted), .muted),
        (.call(.listening, notice: "Not pasted."), .waiting),
    ])
    func eachPillHasAFace(_ pill: Pill, _ face: SquareFace) {
        #expect(SquareFace(pill) == face)
    }

    @Test(arguments: SquareFace.allCases)
    func aFaceRepeatsWithoutAJump(_ face: SquareFace) {
        for joint in SquarePose.Joint.allCases {
            #expect(abs(face.pose(at: 0)[joint] - face.pose(at: SquareFace.cycle)[joint]) < 0.0001)
        }
    }

    @Test(arguments: SquareTrick.allCases)
    func aTrickEndsAtRest(_ trick: SquareTrick) {
        let motion = SquareMotion(from: .rest, duration: trick.duration + 0.8) { trick.pose(at: $0, side: 1) }
        for joint in SquarePose.Joint.allCases where joint != .spin {
            #expect(abs(motion.end.pose[joint] - SquarePose.rest[joint]) < 0.03, "\(joint)")
        }
        let next = SquareMotion(from: motion.end, duration: 1) { _ in .rest }
        #expect(abs(next.moments[0].pose[.spin]) < 0.03)
        for (pose, after) in zip(motion.moments, motion.moments.dropFirst()) {
            #expect(abs(after.pose[.spin] - pose.pose[.spin]) < 0.6)
        }
    }

    @Test func aRollCutShortTurnsBackTheShortWay() {
        let roll = SquareMotion(from: .rest, duration: 2.5) { SquareTrick.barrelRoll.pose(at: $0, side: 1) }
        let taken = roll.moment(at: 0.95)
        #expect(taken.pose[.spin] > .pi)
        let next = SquareMotion(from: taken, duration: 1) { _ in .rest }
        #expect(next.moments[0].pose[.spin] < 0)
        #expect(abs(next.end.pose[.spin]) < 0.01)
    }

    @Test func aMoveTakenOverHalfwayStartsWhereItWas() {
        let first = SquareMotion(from: .rest, duration: 2.8) { SquareTrick.lookAround.pose(at: $0, side: 1) }
        let taken = first.moment(at: 0.7)
        #expect(taken.pose[.turn] > 0.3)
        let second = SquareMotion(from: taken, duration: 1) { _ in .rest }
        #expect(second.moments[0] == taken)
        #expect(abs(second.moments[1].pose[.turn] - taken.pose[.turn]) < 0.1)
    }

    @Test func theEyesLookFirst() {
        let motion = SquareMotion(from: .rest, duration: 1) { SquareTrick.glance.pose(at: $0, side: 1) }
        let early = motion.moment(at: 0.3).pose
        #expect(early[.gazeX] > early[.turn])
    }

    @Test(arguments: [(SquareMood.lively, 40.0...60.0), (.calm, 15.0...30.0)])
    func aQuietDayHasOnlySomeTricks(_ mood: SquareMood, _ perHour: ClosedRange<Double>) {
        var generator = SeededGenerator(state: 7)
        var tricks = SquareTricks()
        var done: [SquareTrick] = []
        var now = 0.0
        while now < 8 * 3600 {
            let trick = tricks.pick(at: now, quiet: now, mood: mood, mind: SquareMind(), using: &generator)
            if let trick { done.append(trick) }
            now += (trick?.duration ?? 0) + SquareTricks.gap(quiet: now, mood: mood, using: &generator)
        }
        #expect(perHour.contains(Double(done.count) / 8))
        #expect(zip(done, done.dropFirst()).allSatisfy { $0 != $1 })
        #expect(done.contains(.drift) == (mood == .lively))
    }

    @Test(arguments: [
        (false, false, false, 60.0, true, true), (false, false, true, 60, false, true),
        (false, true, false, 60, false, false),
        (true, false, false, 60, false, false), (false, false, false, 1, false, false),
    ])
    func movesOnlyWhenItMay(
        _ reducesMotion: Bool, _ isLowPower: Bool, _ isOnBattery: Bool, _ sinceKey: Double, _ hovers: Bool,
        _ doesTricks: Bool
    ) {
        let limits = SquareLimits(
            reducesMotion: reducesMotion, isLowPower: isLowPower, isOnBattery: isOnBattery, secondsSinceKey: sinceKey)
        #expect(limits.hovers == hovers)
        #expect(limits.doesTricks == doesTricks)
    }

    @Test(arguments: [
        CGPoint(x: 1628, y: 24), CGPoint(x: 1628, y: 500), CGPoint(x: 24, y: 300), CGPoint(x: 800, y: 900),
    ])
    func driftsAlongItsEdgeAndNeverFar(_ home: CGPoint) {
        let screen = CGRect(x: 0, y: 0, width: 1720, height: 1000)
        let size = CGSize(width: 68, height: 65)
        var generator = SeededGenerator(state: 3)
        for _ in 0..<200 {
            let target = SquareDrift.target(from: home, in: screen, size: size, using: &generator)
            #expect(target.x == home.x || target.y == home.y)
            #expect(hypot(target.x - home.x, target.y - home.y) <= SquareDrift.reach)
            #expect(screen.contains(CGRect(origin: target, size: size)))
        }
    }

    @Test(arguments: [
        (Pill.listening(.text), "Listening", "tab dubs · esc cancels" as String?),
        (.sending(3), "Sending in 3", "esc stops"),
        (.call(.muted), "Call · mic off", "esc ends the call"),
        (.call(.listening, notice: "Not pasted."), "Call · listening", "Not pasted."),
        (.speaking(SpeakingState(speaker: SpeakerIdentity(from: "Docs"), queued: 2)), "Docs", "+2 waiting · esc skips"),
        (.message("No mic."), "No mic.", nil),
    ])
    func theSignSaysWhatHappens(_ pill: Pill, _ title: String, _ detail: String?) throws {
        let sign = try #require(SquareSign(pill))
        #expect(sign.title == title)
        #expect(sign.detail == detail)
    }

    @Test func theSignTakesTheSpeakersColour() throws {
        let explicit = HexColor(rgb: 0x112233)
        let named = SquareSign(.speaking(SpeakingState(speaker: SpeakerIdentity(from: "Scout", color: explicit))))
        #expect(named?.tint == .speaker(explicit.liftedForDarkSurface))
        let derived = SquareSign(.speaking(SpeakingState(speaker: SpeakerIdentity(from: "Scout"))))
        #expect(derived?.tint == .speaker(HexColor.forSpeaker("Scout").liftedForDarkSurface))
        #expect(SquareSign(.speaking(SpeakingState()))?.tint == .amber)
        #expect(
            SquareSign(.speaking(SpeakingState(speaker: SpeakerIdentity(from: nil, color: explicit))))?.tint == .amber)
        #expect(HexColor(rgb: 0x000000).liftedForHighContrast.rgb > HexColor(rgb: 0x000000).liftedForDarkSurface.rgb)
    }

    @Test func aCallSignShowsTheSpeakingAgentAndReturnsToListening() throws {
        let scout = SpeakerIdentity(from: "Scout", color: HexColor(rgb: 0x112233))
        let builder = SpeakerIdentity(from: "Builder", color: HexColor(rgb: 0x34B37E))
        let firstPill = Pill.call(.speaking, speaking: SpeakingState(speaker: scout))
        let first = try #require(SquareSign(firstPill))
        #expect(first.title == "Scout")
        #expect(first.detail == "esc ends the call")
        #expect(first.tint == .speaker(scout.resolvedColor!.liftedForDarkSurface))
        #expect(SquareSign.speakerColor(for: firstPill) == scout.resolvedColor!.liftedForDarkSurface)
        let lock = LockName(app: "Kagan", place: "Message", processID: 1)
        let locked = try #require(
            SquareSign(.call(.speaking, lock: lock, speaking: SpeakingState(speaker: scout))))
        #expect(locked.title == "Scout")
        #expect(locked.detail == "in Kagan · esc ends")
        let secondPill = Pill.call(.speaking, speaking: SpeakingState(speaker: builder))
        let second = try #require(SquareSign(secondPill))
        #expect(second.title == "Builder")
        #expect(second.tint != first.tint)
        #expect(first.title != second.title)
        let listening = try #require(SquareSign(.call(.listening)))
        #expect(listening.title == "Call · listening")
        #expect(listening.tint == .green)
        #expect(SquareSign.speakerColor(for: .call(.listening)) == nil)
        let unnamed = try #require(SquareSign(.call(.speaking)))
        #expect(unnamed.title == "Call · speaking")
        #expect(unnamed.tint == .green)
        #expect(SquareSign.speakerColor(for: .call(.speaking)) == nil)
    }

    @Test func theSignChangesWithTheNextSpeaker() throws {
        let first = SpeakerIdentity(from: "Scout", color: HexColor(rgb: 0x112233))
        let second = SpeakerIdentity(from: "Builder", color: HexColor(rgb: 0x34B37E))
        var queue = SpeechQueue()
        _ = queue.helperBecameReady()
        _ = queue.enqueue("First speaker here.", tone: .normal, identity: first)
        _ = queue.enqueue("Second speaker here.", tone: .normal, identity: second, speaker: "female")
        let firstState = try #require(queue.speakingState)
        let firstSign = try #require(SquareSign(.speaking(firstState)))
        #expect(firstSign.title == "Scout")
        #expect(firstSign.tint == .speaker(HexColor(rgb: 0x112233).liftedForDarkSurface))
        _ = queue.skipCurrent()
        let secondState = try #require(queue.speakingState)
        let secondSign = try #require(SquareSign(.speaking(secondState)))
        #expect(secondSign.title == "Builder")
        #expect(secondSign.tint == .speaker(HexColor(rgb: 0x34B37E).liftedForDarkSurface))
        #expect(firstSign.tint != secondSign.tint)
    }

    @Test func theSquareOffersMatchedTonesAndSizes() {
        #expect(SquareColor.allCases.first == .ember)
        #expect((4...6).contains(SquareColor.allCases.count))
        for color in SquareColor.allCases {
            let tones = color.tones
            #expect(tones.base != tones.highlight && tones.base != tones.engrave && tones.highlight != tones.engrave)
        }
        #expect(SquareSize.allCases == [.small, .regular, .large])
        #expect(SquareSize.regular.scale == 1)
        #expect(SquareSize.small.bodySize.width < SquareSize.regular.bodySize.width)
        #expect(SquareSize.large.bodySize.width > SquareSize.regular.bodySize.width)
        #expect(SquareSize.scale(for: SquareSize.regular.bodySize) == 1)
        #expect(SquareSize.scale(for: SquareSize.large.bodySize) == SquareSize.large.scale)
    }

    @Test func theSignIsEmptyAtRestAndKeepsTheLastWords() {
        #expect(SquareSign(.idle) == nil)
        let words = "these are the first words and these are the last"
        #expect(SquareSign(.listening(.text), words: words)?.detail == "…ords and these are the last")
        #expect(SquareSign(.listening(.text), words: "hello")?.detail == "hello")
    }

    @Test func aSentTurnWaitsForItsAnswer() {
        var patience = SquarePatience()
        #expect(patience.wait(after: .idle, at: 0) == SquarePatience.idle)
        #expect(patience.wait(after: .sending(1), at: 10) == SquarePatience.answer)
        #expect(patience.wait(after: .listening(.text), at: 60) == SquarePatience.answer - 50)
        #expect(patience.wait(after: .speaking(SpeakingState()), at: 70) == SquarePatience.idle)
        #expect(patience.wait(after: .working(.text), at: 80) == SquarePatience.answer)
        #expect(patience.wait(after: .message("No mic."), at: 300) == SquarePatience.idle)
    }

    @Test func theSquareLeavesOverTheNearestFreeEdge() {
        let screen = CGRect(x: 0, y: 0, width: 1720, height: 1000)
        let right = CGRect(x: 1720, y: 0, width: 1720, height: 1000)
        let corner = CGRect(x: 1650, y: 30, width: 61, height: 59)
        #expect(SquarePerch.exit(from: corner.offsetBy(dx: 0, dy: 300), screen: screen, others: []).x > screen.maxX)
        #expect(SquarePerch.exit(from: corner.offsetBy(dx: 0, dy: 300), screen: screen, others: [right]).y < 0)
    }

    @Test(arguments: [
        CGRect(x: 500, y: 40, width: 700, height: 60), CGRect(x: 0, y: 40, width: 1720, height: 60),
        CGRect(x: 1400, y: 900, width: 300, height: 30), CGRect(x: 0, y: 0, width: 1720, height: 1000),
        CGRect(x: 0, y: 0, width: 860, height: 1000),
    ])
    func thePerchIsNearTheTextAndNeverOnIt(field: CGRect) throws {
        let screen = CGRect(x: 0, y: 0, width: 1720, height: 1000)
        let size = CGSize(width: 61, height: 59)
        for x in [0.0, 0.5, 0.99] {
            let caret = CGRect(x: field.minX + field.width * x, y: field.midY, width: 1, height: 18)
            let line = field.height > 160 ? caret : field
            let origin = try #require(SquarePerch.origin(beside: field, caret: caret, in: screen, size: size))
            let square = CGRect(origin: origin, size: size)
            #expect(!square.intersects(line))
            #expect(screen.contains(square))
            #expect(square.insetBy(dx: -40, dy: -40).intersects(field))
        }
    }

    @Test func theQuietCornerIsAwayFromTheText() {
        let screen = CGRect(x: 0, y: 0, width: 1720, height: 1000)
        let size = CGSize(width: 61, height: 59)
        let low = CGRect(x: 900, y: 40, width: 800, height: 60)
        let middle = CGRect(x: 400, y: 40, width: 600, height: 60)
        #expect(SquarePerch.corner(awayFrom: low, in: screen, size: size) == PillPosition(x: 1, y: 1))
        #expect(SquarePerch.corner(awayFrom: middle, in: screen, size: size) == .corner)
        #expect(SquarePerch.corner(awayFrom: screen, in: screen, size: size) == .corner)
    }

    @Test func theSquareSnapsBackToItsCorner() {
        let screen = CGRect(x: 0, y: 60, width: 1720, height: 940)
        let size = CGSize(width: 68, height: 65)
        let corner = PillPosition.resolvedOrigin(for: .corner, in: screen, pillSize: size)
        #expect(corner == CGPoint(x: 1628, y: 84))
        let near = CGPoint(x: corner.x - 8, y: corner.y + 6)
        #expect(PillPosition.from(origin: near, in: screen, pillSize: size, home: .corner) == nil)
        let middle = PillPosition.defaultOrigin(in: screen, pillSize: size)
        #expect(PillPosition.from(origin: middle, in: screen, pillSize: size, home: .corner) != nil)
    }
}
