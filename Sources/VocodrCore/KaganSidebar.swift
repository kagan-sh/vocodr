import Foundation

public struct KaganSidebar: Decodable, Sendable {
    private struct Reply: Decodable {
        let sidebar: KaganSidebar
    }

    private struct Project: Decodable {
        let id: String
        let name: String
    }

    private struct Thread: Decodable {
        let id: String
        let projectId: String
        let title: String
    }

    private let projects: [Project]
    private let threads: [Thread]

    public init(reply: Data) throws {
        self = try JSONDecoder().decode(Reply.self, from: reply).sidebar
    }

    public func threadID(shownIn windowTitle: String) -> String? {
        let names = Dictionary(projects.map { ($0.id, $0.name) }) { first, _ in first }
        let matches = threads.filter { thread in
            names[thread.projectId].map { "\(thread.title) — \($0)" == windowTitle } ?? false
        }
        return matches.count == 1 ? matches[0].id : nil
    }
}
