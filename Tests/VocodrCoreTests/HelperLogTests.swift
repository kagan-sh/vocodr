import Foundation
import Testing
import VocodrCore

struct HelperLogTests {
    private func openLog(_ contents: Data, limit: UInt64) throws -> (url: URL, handle: FileHandle) {
        let folder = FileManager.default.temporaryDirectory.appending(path: "vocodr-helper-log-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "helper.log")
        try contents.write(to: url)
        let handle = try #require(HelperLog.open(at: url, maximumBytes: limit))
        return (url, handle)
    }

    @Test func clearsTheLogOnceItPassesItsLimit() throws {
        let (url, handle) = try openLog(Data(repeating: 65, count: 101), limit: 100)
        defer {
            try? handle.close()
            try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
        }
        #expect(handle.offsetInFile == 0)
        let size = try FileManager.default.attributesOfItem(atPath: url.path(percentEncoded: false))[.size] as? NSNumber
        #expect(size?.intValue == 0)
    }

    @Test func keepsTheLogUnderTheLimitAndAppends() throws {
        let (url, handle) = try openLog(Data(repeating: 65, count: 40), limit: 100)
        defer {
            try? handle.close()
            try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
        }
        #expect(handle.offsetInFile == 40)
        try handle.write(contentsOf: Data("tail".utf8))
        #expect(try Data(contentsOf: url) == Data(repeating: 65, count: 40) + Data("tail".utf8))
    }
}
