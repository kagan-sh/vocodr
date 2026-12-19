import Testing
import VocodrCore

struct DeviceChoiceTests {
    let mac = DeviceChoice.Candidate(uid: "mac", transport: .builtIn)
    let usb = DeviceChoice.Candidate(uid: "usb", transport: .other)
    let airPods = DeviceChoice.Candidate(uid: "airpods", transport: .bluetooth)

    @Test func noPickFollowsTheSystemDefault() {
        #expect(DeviceChoice.speaker(pick: nil, present: [mac, usb], systemDefault: "mac") == "mac")
    }

    @Test func aPresentPickWins() {
        #expect(DeviceChoice.speaker(pick: "usb", present: [mac, usb], systemDefault: "mac") == "usb")
    }

    @Test func aMissingPickFallsBackAndIsUsedAgainWhenItReturns() {
        let unplugged = DeviceChoice.speaker(pick: "usb", present: [mac], systemDefault: "mac")
        let back = DeviceChoice.speaker(pick: "usb", present: [mac, usb], systemDefault: "mac")
        #expect(unplugged == "mac")
        #expect(back == "usb")
    }

    @Test func noDevicesAtAll() {
        #expect(DeviceChoice.speaker(pick: "usb", present: [], systemDefault: nil) == nil)
        #expect(DeviceChoice.microphone(pick: nil, present: [], systemDefault: nil) == nil)
    }

    @Test func aBluetoothDefaultMicrophoneGivesWayToTheBuiltInOne() {
        #expect(DeviceChoice.microphone(pick: nil, present: [airPods, mac], systemDefault: "airpods") == "mac")
    }

    @Test func aBluetoothDefaultSpeakerStays() {
        #expect(DeviceChoice.speaker(pick: nil, present: [airPods, mac], systemDefault: "airpods") == "airpods")
    }

    @Test func aPickedBluetoothMicrophoneIsUsed() {
        #expect(
            DeviceChoice.microphone(pick: "airpods", present: [airPods, mac], systemDefault: "airpods") == "airpods")
    }

    @Test func aMissingPickFallsBackPastABluetoothDefault() {
        #expect(DeviceChoice.microphone(pick: "usb", present: [airPods, mac], systemDefault: "airpods") == "mac")
    }

    @Test func aBluetoothDefaultStaysWithoutABuiltInMicrophone() {
        #expect(DeviceChoice.microphone(pick: nil, present: [airPods, usb], systemDefault: "airpods") == "airpods")
    }

    @Test func aWiredDefaultMicrophoneStays() {
        #expect(DeviceChoice.microphone(pick: nil, present: [usb, mac], systemDefault: "usb") == "usb")
    }
}

struct DeviceShortNameTests {
    @Test(arguments: [
        ("HyperX QuadCast S", "HyperX QuadCast S"),
        ("MacBook Pro Microphone", "MacBook Pro"),
        ("MacBook Pro Speakers", "MacBook Pro"),
        ("Sam’s AirPods Pro", "AirPods Pro"),
        ("Sam's AirPods", "AirPods"),
        ("Microphone", "Microphone"),
        ("Elgato Wave XLR with a very long name", "Elgato Wave XLR with a…"),
    ])
    func shortensTheName(name: String, short: String) {
        #expect(DeviceChoice.shortName(name) == short)
    }
}
