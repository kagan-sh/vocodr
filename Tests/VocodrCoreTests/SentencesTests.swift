import Testing
import VocodrCore

struct SentencesTests {
    @Test(arguments: [
        ("On it.", ["Okay, on it."]),
        ("Found it. The test used the wrong time zone.", ["Found it. The test used the wrong time zone."]),
        (
            "I found the bug. The test used the wrong time zone.",
            ["I found the bug.", "The test used the wrong time zone."]
        ),
        ("Yes. Done. All tests pass.", ["Yes. Done. All tests pass."]),
        ("PR 314 changed line 42 in main.rs.", ["PR 314 changed line 42 in main.rs."]),
        ("It is done! Do you want more? Yes.", ["It is done!", "Do you want more?", "Yes."]),
        ("It costs 3.5 dollars.", ["It costs 3.5 dollars."]),
        ("Wait... what?", ["Okay, wait... what?"]),
        ("I was going to... stop there.", ["I was going to... stop there."]),
        ("He said \"stop.\" Then he left.", ["He said \"stop.\"", "Then he left."]),
        ("The first line\nthe second line", ["The first line", "the second line"]),
        ("  lots   of\tspace.  ", ["Okay, lots of space."]),
        ("", []),
        (" \n ", []),
    ])
    func splits(_ text: String, _ expected: [String]) {
        #expect(Sentences.split(text) == expected)
    }

    @Test(arguments: [
        ("Done.", "Okay, done."),
        ("I'm on it.", "Okay, I'm on it."),
        ("CI is green.", "Okay, CI is green."),
        ("Okay, done.", "Okay, done."),
        ("OK.", "OK."),
        ("Fixing the build now.", "Fixing the build now."),
        ("A quick fix.", "Okay, a quick fix."),
        ("Done → merged ✅", "Okay, done → merged ✅"),
        ("✅", "✅"),
    ])
    func padsASayThatIsOneShortLine(_ text: String, _ expected: String) {
        #expect(Sentences.split(text) == [expected])
    }
}
