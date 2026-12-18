import Foundation
import Testing
import VocodrCore

struct ModelFoldersTests {
    let root = URL.temporaryDirectory.appending(
        path: "ModelFoldersTests-\(UUID().uuidString)", directoryHint: .isDirectory)
    let folders: ModelFolders
    let catalog: Catalog

    init() throws {
        folders = ModelFolders(root: root)
        catalog = try Fixture.catalog(Fixture.shared)
    }

    private func write(_ path: String, in id: String) throws {
        let url = folders.folder(of: id).appending(path: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("w".utf8).write(to: url)
    }

    private func installed() -> Set<String> {
        Set(catalog.models.filter { $0.engine != .uv && folders.isComplete($0) }.map(\.id))
    }

    @Test func anEarlierInstallKeepsItsVoiceAndMovesItsWeightsToThePart() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try write("model.bin", in: "ryan")
        folders.adoptSharedWeights(catalog)
        #expect(installed() == ["weights", "ryan"])
        #expect(FileManager.default.fileExists(atPath: folders.folder(of: "weights").appending(path: "model.bin").path))
        folders.adoptSharedWeights(catalog)
        #expect(installed() == ["weights", "ryan"], "a second launch changes nothing")
    }

    @Test func aSpeakerIsDownloadedOnlyWhenItsFolderIsThere() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try write("model.bin", in: "weights")
        #expect(installed() == ["weights"])
        try FileManager.default.createDirectory(at: folders.folder(of: "aiden"), withIntermediateDirectories: true)
        #expect(installed() == ["weights", "aiden"])
    }
}
