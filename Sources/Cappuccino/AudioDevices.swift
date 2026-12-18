import CappuccinoCore
import CoreAudio
import Foundation
import Observation

struct AudioDevice: Hashable, Identifiable {
    let id: AudioDeviceID
    let uid: String
    let name: String
}

/// The devices for one direction, the system default, and the person's saved pick (a stable UID).
struct DeviceRoute: Equatable {
    var devices: [AudioDevice] = []
    var systemDefault: AudioDevice?
    var pick: String?

    var current: AudioDevice? {
        let uid = DeviceChoice.resolve(pick: pick, present: devices.map(\.uid), systemDefault: systemDefault?.uid)
        return devices.first { $0.uid == uid } ?? systemDefault
    }

    /// The pick while its device is present; nil (System Default) while it is gone.
    var selection: String? {
        devices.contains { $0.uid == pick } ? pick : nil
    }
}

/// Every microphone and speaker on the Mac, kept live from CoreAudio, and which ones to use.
@MainActor
@Observable
final class AudioDevices {
    private enum Key {
        static let microphone = "microphoneUID"
        static let speaker = "speakerUID"
    }

    private(set) var microphones = DeviceRoute()
    private(set) var speakers = DeviceRoute() {
        didSet {
            if speakers.current != oldValue.current { onSpeakerChange(speakers.current) }
        }
    }

    var microphoneSelection: String? {
        get { microphones.selection }
        set {
            microphones.pick = newValue
            store.set(newValue, forKey: Key.microphone)
        }
    }

    var speakerSelection: String? {
        get { speakers.selection }
        set {
            speakers.pick = newValue
            store.set(newValue, forKey: Key.speaker)
        }
    }

    @ObservationIgnored private let store: UserDefaults
    @ObservationIgnored private let onSpeakerChange: @MainActor (AudioDevice?) -> Void

    init(store: UserDefaults = .standard, onSpeakerChange: @escaping @MainActor (AudioDevice?) -> Void) {
        self.store = store
        self.onSpeakerChange = onSpeakerChange
        microphones.pick = store.string(forKey: Key.microphone)
        speakers.pick = store.string(forKey: Key.speaker)
    }

    func start() {
        refresh()
        for selector in [
            kAudioHardwarePropertyDevices, kAudioHardwarePropertyDefaultInputDevice,
            kAudioHardwarePropertyDefaultOutputDevice,
        ] {
            var address = HardwareProperty.address(selector)
            AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main) {
                [weak self] _, _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
        }
    }

    private func refresh() {
        let all = HardwareProperty.deviceIDs().compactMap(HardwareProperty.device)
        microphones.devices = all.filter { HardwareProperty.hasStreams($0.id, scope: kAudioObjectPropertyScopeInput) }
        speakers.devices = all.filter { HardwareProperty.hasStreams($0.id, scope: kAudioObjectPropertyScopeOutput) }
        microphones.systemDefault = HardwareProperty.defaultDevice(kAudioHardwarePropertyDefaultInputDevice)
        speakers.systemDefault = HardwareProperty.defaultDevice(kAudioHardwarePropertyDefaultOutputDevice)
    }
}

private enum HardwareProperty {
    static func address(
        _ selector: AudioObjectPropertySelector, scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    static func deviceIDs() -> [AudioDeviceID] {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var address = address(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return ids
    }

    static func defaultDevice(_ selector: AudioObjectPropertySelector) -> AudioDevice? {
        var address = address(selector)
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id) == noErr,
            id != kAudioObjectUnknown
        else { return nil }
        return device(id)
    }

    static func device(_ id: AudioDeviceID) -> AudioDevice? {
        guard let uid = string(id, kAudioDevicePropertyDeviceUID),
            let name = string(id, kAudioObjectPropertyName),
            !isHidden(id)
        else { return nil }
        return AudioDevice(id: id, uid: uid, name: name)
    }

    static func hasStreams(_ id: AudioDeviceID, scope: AudioObjectPropertyScope) -> Bool {
        var address = address(kAudioDevicePropertyStreams, scope: scope)
        var size: UInt32 = 0
        return AudioObjectGetPropertyDataSize(id, &address, 0, nil, &size) == noErr && size > 0
    }

    private static func isHidden(_ id: AudioDeviceID) -> Bool {
        var address = address(kAudioDevicePropertyIsHidden)
        var hidden: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(id, &address, 0, nil, &size, &hidden) == noErr && hidden != 0
    }

    private static func string(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var address = address(selector)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }
}
