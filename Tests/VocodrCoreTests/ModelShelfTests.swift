import Testing
import VocodrCore

struct ModelShelfTests {
    let catalog: Catalog
    let kokoro: CatalogEntry
    let caramel: CatalogEntry

    init() throws {
        catalog = try Fixture.catalog(Fixture.standard)
        kokoro = try #require(catalog.entry("kokoro"))
        caramel = try #require(catalog.entry("caramel"))
    }

    @Test func aRowGoesFromNotDownloadedToActive() {
        var shelf = ModelShelf(installed: [])
        #expect(shelf.state(of: kokoro, active: []) == .notDownloaded)
        let beganKokoro = shelf.begin(kokoro)
        #expect(beganKokoro)
        shelf.advance("kokoro", to: 0.4)
        #expect(shelf.state(of: kokoro, active: []) == .downloading(0.4))
        shelf.finish("kokoro")
        #expect(shelf.state(of: kokoro, active: []) == .downloaded)
        #expect(shelf.state(of: kokoro, active: ["kokoro"]) == .active)
    }

    @Test func cancelGoesBackToNotDownloaded() {
        var shelf = ModelShelf(installed: [])
        let beganKokoro = shelf.begin(kokoro)
        #expect(beganKokoro)
        shelf.advance("kokoro", to: 0.7)
        shelf.cancel("kokoro")
        #expect(shelf.state(of: kokoro, active: []) == .notDownloaded)
        shelf.finish("kokoro")
        #expect(shelf.state(of: kokoro, active: []) == .notDownloaded, "a late finish after cancel is ignored")
    }

    @Test func doesNotStartTwiceOrOverAnInstalledModel() {
        var shelf = ModelShelf(installed: ["kokoro"])
        let beganKokoro = shelf.begin(kokoro)
        #expect(!beganKokoro)
        let beganCaramel = shelf.begin(caramel)
        #expect(beganCaramel)
        let beganCaramelAgain = shelf.begin(caramel)
        #expect(!beganCaramelAgain)
    }

    @Test func aFailureShowsUntilTheNextTry() {
        var shelf = ModelShelf(installed: [])
        _ = shelf.begin(kokoro)
        shelf.fail("kokoro", "bad hash")
        #expect(shelf.state(of: kokoro, active: []) == .notDownloaded)
        #expect(shelf.failure(of: "kokoro") == "bad hash")
        _ = shelf.begin(kokoro)
        #expect(shelf.failure(of: "kokoro") == nil)
    }

    @Test func aModelWithoutItsPartsIsNotDownloadedAndCanBeDownloaded() {
        var shelf = ModelShelf(installed: ["caramel"])
        #expect(shelf.state(of: caramel, active: ["caramel"]) == .notDownloaded)
        let began = shelf.begin(caramel)
        #expect(began)
        shelf.installPart("env")
        shelf.finish("caramel")
        #expect(shelf.state(of: caramel, active: ["caramel"]) == .active)
    }

    @Test func refusesToDeleteTheActiveModel() throws {
        let shelf = ModelShelf(installed: ["kokoro"])
        #expect(throws: ModelShelf.Refusal.inUse) {
            var copy = shelf
            _ = try copy.remove("kokoro", active: ["kokoro"], catalog: catalog)
        }
        #expect(shelf.state(of: kokoro, active: ["kokoro"]) == .active)
        #expect(throws: ModelShelf.Refusal.notDownloaded) {
            var copy = shelf
            _ = try copy.remove("caramel", active: [], catalog: catalog)
        }
    }

    @Test func deletingTheLastUserOfAPartDeletesThePart() throws {
        let catalog = try Fixture.catalog(
            Fixture.standard + [
                Fixture.entry("qwen", kind: "voice", engine: "qwen3-tts", requires: ["env"])
            ])
        var shelf = ModelShelf(installed: ["caramel", "qwen", "env", "kokoro"])
        let removedCaramel = try shelf.remove("caramel", active: ["kokoro"], catalog: catalog)
        #expect(removedCaramel == ["caramel"])
        #expect(shelf.installed.contains("env"))
        let removedQwen = try shelf.remove("qwen", active: ["kokoro"], catalog: catalog)
        #expect(removedQwen == ["qwen", "env"])
        #expect(shelf.installed == ["kokoro"])
    }

    @Test func sharedWeightsGoWithTheLastSpeakerThatUsesThem() throws {
        let catalog = try Fixture.catalog(Fixture.shared)
        var shelf = ModelShelf(installed: ["ryan", "aiden", "weights", "env", "caramel"])
        #expect(shelf.removal(of: "ryan", catalog: catalog) == ["ryan"])
        let removedRyan = try shelf.remove("ryan", active: [], catalog: catalog)
        #expect(removedRyan == ["ryan"])
        #expect(shelf.isReady(try #require(catalog.entry("aiden"))))
        let removedAiden = try shelf.remove("aiden", active: [], catalog: catalog)
        #expect(removedAiden == ["aiden", "weights"], "the helper stays: Caramel still needs it")
        #expect(shelf.installed == ["env", "caramel"])
    }

    @Test func readyNeedsTheParts() {
        #expect(!ModelShelf(installed: ["caramel"]).isReady(caramel))
        #expect(ModelShelf(installed: ["caramel", "env"]).isReady(caramel))
    }

    @Test func sizesCountMissingPartsAndDownloadedBytes() throws {
        let caramel = try #require(catalog.entry("caramel"))
        let kokoro = try #require(catalog.entry("kokoro"))
        let empty = ModelShelf(installed: [])
        #expect(empty.downloadSize(of: caramel, catalog: catalog) == 20)
        #expect(empty.spaceUsed(catalog: catalog) == 0)

        let installed = ModelShelf(installed: ["env", "caramel"])
        #expect(installed.downloadSize(of: caramel, catalog: catalog) == 0)
        #expect(installed.spaceUsed(catalog: catalog) == 20)
        #expect(installed.sizeOnDisk(of: caramel, catalog: catalog) == 10)
        #expect(installed.sizeOnDisk(of: kokoro, catalog: catalog) == 10)
        #expect(installed.freedSize(byDeleting: caramel, catalog: catalog) == 20)
    }

    @Test func sharedSpeakerCountsItsWeightsOnDisk() throws {
        let catalog = try Fixture.catalog(Fixture.shared)
        let aiden = try #require(catalog.entry("aiden"))
        let shelf = ModelShelf(installed: ["aiden", "weights", "env", "caramel"])
        #expect(shelf.sizeOnDisk(of: aiden, catalog: catalog) == 10)
        #expect(shelf.downloadSize(of: aiden, catalog: catalog) == 0)
        #expect(shelf.freedSize(byDeleting: aiden, catalog: catalog) == 10)
    }
}

struct VoicePickTests {
    let catalog: Catalog

    init() throws {
        catalog = try Fixture.catalog(Fixture.standard)
    }

    @Test func keepsTheReadyPick() {
        let shelf = ModelShelf(installed: ["caramel", "env", "kokoro"])
        #expect(VoicePick.choose(preferred: "caramel", catalog: catalog, isReady: shelf.isReady) == .picked("caramel"))
    }

    @Test func fallsBackToANativeVoiceWhenTheHelperIsMissing() {
        let shelf = ModelShelf(installed: ["caramel", "kokoro"])
        let pick = VoicePick.choose(preferred: "caramel", catalog: catalog, isReady: shelf.isReady)
        #expect(pick == .fallback("kokoro", missing: "caramel"))
        #expect(pick.speaking == "kokoro")
    }

    @Test func saysWhenNothingCanSpeak() {
        let shelf = ModelShelf(installed: ["caramel"])
        let pick = VoicePick.choose(preferred: "caramel", catalog: catalog, isReady: shelf.isReady)
        #expect(pick == .none(missing: "caramel"))
        #expect(pick.speaking == nil)
    }

    @Test func anUnknownPickFallsBack() {
        let shelf = ModelShelf(installed: ["kokoro"])
        #expect(
            VoicePick.choose(preferred: "gone", catalog: catalog, isReady: shelf.isReady)
                == .fallback("kokoro", missing: "gone"))
    }
}
