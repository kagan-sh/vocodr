import Foundation
import Testing
import VocodrCore

struct KaganSidebarTests {
    private let reply = Data(
        """
        {"sidebar":{"sections":[],
        "projects":[{"id":"p1","name":"garden","kind":"standard"},{"id":"p2","name":"kitchen","kind":"standard"}],
        "threads":[{"id":"t1","projectId":"p1","title":"plan"},{"id":"t2","projectId":"p2","title":"plan"},
        {"id":"t3","projectId":"p1","title":"twin"},{"id":"t4","projectId":"p1","title":"twin"},
        {"id":"t5","projectId":"gone","title":"lost"}]}}
        """.utf8)

    @Test(arguments: [
        ("plan — garden", "t1"), ("plan — kitchen", "t2"), ("twin — garden", nil), ("lost — garden", nil),
        ("plan", nil), ("kagan", nil),
    ])
    func findsTheOneThreadTheWindowShows(_ title: String, _ id: String?) throws {
        #expect(try KaganSidebar(reply: reply).threadID(shownIn: title) == id)
    }

    @Test func refusesAReplyItCannotRead() {
        #expect(throws: DecodingError.self) { try KaganSidebar(reply: Data("{}".utf8)) }
    }
}
