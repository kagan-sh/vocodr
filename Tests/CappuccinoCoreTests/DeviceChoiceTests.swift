import CappuccinoCore
import Testing

struct DeviceChoiceTests {
    @Test func noPickFollowsTheSystemDefault() {
        #expect(DeviceChoice.resolve(pick: nil, present: ["mac", "usb"], systemDefault: "mac") == "mac")
    }

    @Test func aPresentPickWins() {
        #expect(DeviceChoice.resolve(pick: "usb", present: ["mac", "usb"], systemDefault: "mac") == "usb")
    }

    @Test func aMissingPickFallsBackAndIsUsedAgainWhenItReturns() {
        let unplugged = DeviceChoice.resolve(pick: "usb", present: ["mac"], systemDefault: "mac")
        let back = DeviceChoice.resolve(pick: "usb", present: ["mac", "usb"], systemDefault: "mac")
        #expect(unplugged == "mac")
        #expect(back == "usb")
    }

    @Test func noDevicesAtAll() {
        #expect(DeviceChoice.resolve(pick: "usb", present: [], systemDefault: nil) == nil)
    }
}
