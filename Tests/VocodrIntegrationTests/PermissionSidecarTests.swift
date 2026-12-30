import Testing
@testable import Vocodr

struct PermissionSidecarTests {
    @Test(arguments: [
        (PermissionSidecar.Kind.microphone, false),
        (.paste, true),
        (.screen, true),
    ])
    func dragIconShowsWhereTheListTakesApps(kind: PermissionSidecar.Kind, expected: Bool) {
        #expect(kind.listTakesApps == expected)
    }
}
