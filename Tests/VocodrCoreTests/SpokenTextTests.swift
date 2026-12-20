import Testing
import VocodrCore

struct SpokenTextTests {
    @Test(arguments: [
        (
            "PR 314 changed line 42 in main.rs.",
            "Pull request three hundred fourteen changed line forty-two in main dot R.S."
        ),
        ("Fixed issue #12.", "Fixed issue number twelve."),
        ("It costs 3.5 dollars.", "It costs three point five dollars."),
        ("About 1,000 lines.", "About one thousand lines."),
        ("Two PRs and the CLI.", "Two pull requests and the C.L.I."),
        ("Edit README.md and Package.swift.", "Edit README dot M.D. and Package dot swift."),
        ("The config.json file.", "The config dot json file."),
        ("Run speech_queue in src/core.", "Run speech queue in src slash core."),
        ("Tests pass 100% & ship it.", "Tests pass one hundred percent and ship it."),
        ("I fixed it and all tests pass.", "I fixed it and all tests pass."),
        ("Wait... what?", "Wait... what?"),
    ])
    func keepsWhatAlreadyWorked(_ text: String, _ expected: String) {
        #expect(SpokenText.from(text) == expected)
    }

    @Test(arguments: [
        ("I **really** mean it.", "I really mean it."),
        ("Run `cargo test` now.", "Run cargo test now."),
        ("## Summary", "Summary"),
        ("> Quoted line here.", "Quoted line here."),
        ("- First item here.", "First item here."),
        ("2. Second item here.", "Second item here."),
        ("I *really* mean it.", "I really mean it."),
        ("The __init__ file.", "The init file."),
    ])
    func dropsMarkdown(_ text: String, _ expected: String) {
        #expect(SpokenText.from(text) == expected)
    }

    @Test(arguments: [
        ("Build → green — tests ≥ ninety percent pass.", "Build, green, tests ninety percent pass."),
        ("Tests: twelve -> zero failures.", "Tests: twelve, zero failures."),
        ("It works -- mostly.", "It works, mostly."),
        ("Done ✅ and pushed.", "Done and pushed."),
        ("Shipped it 🙂", "Shipped it"),
        ("Thumbs up 👍🏽 from me.", "Thumbs up from me."),
        ("Shipped 🇦🇺 and 1️⃣ more.", "Shipped and one more."),
        ("Use a | b or ~5 tries.", "Use a b or five tries."),
        ("A well-known fix.", "A well-known fix."),
    ])
    func dropsSymbolsAndEmoji(_ text: String, _ expected: String) {
        #expect(SpokenText.from(text) == expected)
    }

    @Test(arguments: [
        ("See https://github.com/x/y for details.", "See a link for details."),
        ("Docs at www.example.com.", "Docs at a link."),
        ("Commit a1b2c3d fixed it.", "Commit fixed it."),
        ("Thread thr_0123456789abcdef0123456789abcdef is done.", "Thread is done."),
        ("I added a decade of tests.", "I added a decade of tests."),
    ])
    func dropsLinksAndIDs(_ text: String, _ expected: String) {
        #expect(SpokenText.from(text) == expected)
    }

    @Test(arguments: [
        ("The bug was in utils/config.py.", "The bug was in config dot py."),
        ("Look in src/app/main.rs now.", "Look in main dot R.S. now."),
        ("Run it in ~/src, then ship it.", "Run it in src, then ship it."),
        ("It lives in /usr/local/bin today.", "It lives in bin today."),
        ("Read ./build/log.txt first.", "Read log dot T.X.T. first."),
        ("Keep it and/or drop it.", "Keep it and slash or drop it."),
    ])
    func keepsTheLastNameOfAPath(_ text: String, _ expected: String) {
        #expect(SpokenText.from(text) == expected)
    }

    @Test(arguments: [
        ("Version 1.18.1 fixes it.", "Version one point eighteen point one fixes it."),
        ("Release 0.18.0 is out.", "Release version zero point eighteen point zero is out."),
        ("Run it on v1.2.3 first.", "Run it on version one point two point three first."),
        ("Try v2 now.", "Try version two now."),
        ("I bumped tokio to 1.40 today.", "I bumped tokio to one point four zero today."),
        ("It takes 250ms and 3GB.", "It takes two hundred fifty milliseconds and three gigabytes."),
        ("It took 1 s, then 3.5s.", "It took one second, then three point five seconds."),
        ("It uses 512 KB and 20 MB.", "It uses five hundred twelve kilobytes and twenty megabytes."),
    ])
    func readsVersionsDecimalsAndUnits(_ text: String, _ expected: String) {
        #expect(SpokenText.from(text) == expected)
    }

    @Test(arguments: [
        ("Fix parseConfig in useEffect.", "Fix parse config in use effect."),
        ("The JSONDecoder in SwiftUI.", "The J.S.O.N. decoder in Swift U.I."),
        ("Run speech_queue now.", "Run speech queue now."),
        ("Run test_parse_config_v2 now.", "Run test parse config v2 now."),
    ])
    func splitsIdentifiers(_ text: String, _ expected: String) {
        #expect(SpokenText.from(text) == expected)
    }

    @Test(arguments: [
        ("TODO: fix the API.", "To do: fix the A.P.I."),
        ("OK, it is NOT done.", "Okay, it is not done."),
        ("The CI and the API.", "The C.I. and the A.P.I."),
    ])
    func saysCapitalWordsButSpellsAcronyms(_ text: String, _ expected: String) {
        #expect(SpokenText.from(text) == expected)
    }

    @Test(arguments: [
        ("The CLI reads an env var.", "The C.L.I. reads an environment variable."),
        ("Set two env vars.", "Set two environment variables."),
        ("Clone the repo.", "Clone the repository."),
        ("Repos are synced.", "Repositories are synced."),
        ("Hi, I'm Vocodr.", "Hi, I'm Vocoder."),
        ("Install vocodr now.", "Install vocoder now."),
    ])
    func expandsJargon(_ text: String, _ expected: String) {
        #expect(SpokenText.from(text) == expected)
    }
}
