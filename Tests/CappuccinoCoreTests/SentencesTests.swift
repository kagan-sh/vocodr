import CappuccinoCore
import Testing

struct SentencesTests {
    @Test(arguments: [
        ("On it.", ["On it."]),
        ("Found it. The test used the wrong time zone.", ["Found it. The test used the wrong time zone."]),
        ("I found the bug. The test used the wrong time zone.", ["I found the bug.", "The test used the wrong time zone."]),
        ("Yes. Done. All tests pass.", ["Yes. Done. All tests pass."]),
        ("PR 314 changed line 42 in main.rs.", ["PR 314 changed line 42 in main.rs."]),
        ("It is done! Do you want more? Yes.", ["It is done!", "Do you want more?", "Yes."]),
        ("It costs 3.5 dollars.", ["It costs 3.5 dollars."]),
        ("Wait... what?", ["Wait... what?"]),
        ("He said \"stop.\" Then he left.", ["He said \"stop.\"", "Then he left."]),
        ("The first line\nthe second line", ["The first line", "the second line"]),
        ("  lots   of\tspace.  ", ["lots of space."]),
        ("", []),
        (" \n ", []),
    ])
    func splits(_ text: String, _ expected: [String]) {
        #expect(Sentences.split(text) == expected)
    }
}
