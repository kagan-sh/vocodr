import Testing
import VocodrCore

struct CustomDictionaryTests {
    @Test func emptyDictionaryLeavesTextUnchanged() {
        let dictionary = CustomDictionary()
        #expect(dictionary.entries.isEmpty)
        #expect(dictionary.apply(to: "hello vocoder") == "hello vocoder")
    }

    @Test func replacesWholeWordsIgnoringCase() throws {
        var dictionary = CustomDictionary()
        try dictionary.add(aliases: ["vocoder", "vocal"], replacement: "Vocodr")
        try dictionary.add(aliases: ["caden"], replacement: "Kagan")

        #expect(
            dictionary.apply(to: "Ask CADEN about vocoder and VOCAL!") == "Ask Kagan about Vocodr and Vocodr!")
    }

    @Test func skipsPartialWordMatches() throws {
        var dictionary = CustomDictionary()
        try dictionary.add(aliases: ["vocal", "vocoder"], replacement: "Vocodr")

        #expect(dictionary.apply(to: "subvocal vocoders vocoder_app") == "subvocal vocoders vocoder_app")
    }

    @Test func matchesMultiWordPhrasesLongestFirstWithoutDoubleReplacing() throws {
        var dictionary = CustomDictionary()
        try dictionary.add(aliases: ["kernel"], replacement: "Caramel")
        try dictionary.add(aliases: ["kernel 2"], replacement: "Caramel-2")
        try dictionary.add(aliases: ["caramel"], replacement: "ShouldNotCascade")

        #expect(dictionary.apply(to: "Use kernel 2 and (kernel).") == "Use Caramel-2 and (Caramel).")
    }

    @Test(arguments: [
        (["vocoder"], "Vocodr", "Check vocoder's and vocoder’s logs.", "Check Vocodr's and Vocodr’s logs."),
        (["caramel 2"], "Caramel-2", "Try caramel 2 or caramel-2.", "Try Caramel-2 or caramel-2."),
        (["v2.0"], "Version Two", "Ship v2.0 not v2a0.", "Ship Version Two not v2a0."),
        (["c++"], "C++", "Port c++ code.", "Port C++ code."),
        ([".net"], ".NET", "Use .net not example.net.", "Use .NET not example.net."),
        (["$foo"], "$1\\bar", "Read $foo now.", "Read $1\\bar now."),
        (["(bar)"], "Bar", "Pass (bar) here.", "Pass Bar here."),
    ])
    func handlesDictationPunctuationAndRegexCharacters(
        _ aliases: [String], _ replacement: String, _ input: String, _ expected: String
    ) throws {
        var dictionary = CustomDictionary()
        try dictionary.add(aliases: aliases, replacement: replacement)

        #expect(dictionary.apply(to: input) == expected)
    }

    @Test func mergesAliasesReassignsCollisionsAndPrunesEmptiedEntries() throws {
        var dictionary = CustomDictionary()
        try dictionary.add(aliases: ["vocoder", "vocal"], replacement: "Vocodr")
        let initialID = try #require(dictionary.entries.first?.id)
        try dictionary.add(aliases: ["vocodre", "VOCAL"], replacement: "vocodr")
        #expect(dictionary.entries.first?.id == initialID)
        #expect(
            dictionary.entries
                == [DictionaryEntry(aliases: ["vocoder", "vocal", "vocodre"], replacement: "vocodr")])

        try dictionary.add(aliases: ["vocal"], replacement: "Voice")
        #expect(
            dictionary.entries == [
                DictionaryEntry(aliases: ["vocoder", "vocodre"], replacement: "vocodr"),
                DictionaryEntry(aliases: ["vocal"], replacement: "Voice"),
            ])

        try dictionary.add(aliases: ["vocal"], replacement: "Speech")
        #expect(
            dictionary.entries == [
                DictionaryEntry(aliases: ["vocoder", "vocodre"], replacement: "vocodr"),
                DictionaryEntry(aliases: ["vocal"], replacement: "Speech"),
            ])
    }

    @Test func removesByAliasOrByReplacement() throws {
        var dictionary = CustomDictionary()
        try dictionary.add(aliases: ["vocoder", "vocal"], replacement: "Vocodr")
        try dictionary.add(aliases: ["caden"], replacement: "Kagan")

        let removedAlias = dictionary.remove(term: "VOCAL")
        #expect(removedAlias)
        #expect(dictionary.entries.first == DictionaryEntry(aliases: ["vocoder"], replacement: "Vocodr"))

        let removedEntry = dictionary.remove(term: "vocodr")
        #expect(removedEntry)
        #expect(dictionary.entries == [DictionaryEntry(aliases: ["caden"], replacement: "Kagan")])

        let removedLastAlias = dictionary.remove(term: "caden")
        #expect(removedLastAlias)
        #expect(dictionary.entries.isEmpty)

        let removedMissing = dictionary.remove(term: "missing")
        #expect(!removedMissing)
    }

    @Test func rejectsEmptyAliasesOrReplacement() {
        var dictionary = CustomDictionary()
        #expect(throws: DictionaryError.emptyAliases) {
            try dictionary.add(aliases: ["  ", ","], replacement: "Vocodr")
        }
        #expect(throws: DictionaryError.emptyReplacement) {
            try dictionary.add(aliases: ["vocoder"], replacement: "   ")
        }
    }

    @Test func parsesCommaSeparatedAliases() {
        #expect(
            CustomDictionary.parseAliases(" vocoder, vocal , VOCODER, , kernel 2 ")
                == ["vocoder", "vocal", "kernel 2"])
    }
}
