import CappuccinoCore
import Testing

struct SpokenTextTests {
    @Test(arguments: [
        ("PR 314 changed line 42 in main.rs.", "P.R. three hundred fourteen changed line forty-two in main dot R.S."),
        ("Fixed issue #12.", "Fixed issue number twelve."),
        ("It costs 3.5 dollars.", "It costs three point five dollars."),
        ("Release 0.18.0 is out.", "Release zero dot eighteen dot zero is out."),
        ("About 1,000 lines.", "About one thousand lines."),
        ("Two PRs and the CLI.", "Two P.R.s and the C.L.I."),
        ("Edit README.md and Package.swift.", "Edit README dot M.D. and Package dot swift."),
        ("The config.json file.", "The config dot json file."),
        ("Run speech_queue in src/core.", "Run speech queue in src slash core."),
        ("Tests pass 100% & ship it.", "Tests pass one hundred percent and ship it."),
        ("I fixed it and all tests pass.", "I fixed it and all tests pass."),
        ("Wait... what?", "Wait... what?"),
    ])
    func rewrites(_ text: String, _ expected: String) {
        #expect(SpokenText.from(text) == expected)
    }
}
