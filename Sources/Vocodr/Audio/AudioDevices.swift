import CoreAudio
import Foundation
import Observation
import Synchronization
import VocodrCore

struct AudioDevice: Hashable, Identifiable {
    let id: AudioDeviceID
    let uid: String
    let name: String
    let transport: AudioTransport
}

/// The devices for one direction, the system default, and the person's saved pick (a stable UID).
struct DeviceRoute: Equatable {
    enum Direction {
        case input
        case output
    }

    let direction: Direction
    var devices: [AudioDevice] = []
    var systemDefault: AudioDevice?
    var pick: String?

    /// The device Vocodr really uses: the pick, else the system default, except that a microphone
    /// is never a Bluetooth default while a built-in one exists (see `DeviceChoice.microphone`).
    var current: AudioDevice? {
        let present = devices.map { DeviceChoice.Candidate(uid: $0.uid, transport: $0.transport) }
        let uid =
            switch direction {
            case .input: DeviceChoice.microphone(pick: pick, present: present, systemDefault: systemDefault?.uid)
            case .output: DeviceChoice.speaker(pick: pick, present: present, systemDefault: systemDefault?.uid)
            }
        return devices.first { $0.uid == uid } ?? systemDefault
    }

    /// What "System Default" means here: a microphone may stand in for a Bluetooth default.
    var defaultChoice: AudioDevice? {
        DeviceRoute(direction: direction, devices: devices, systemDefault: systemDefault).current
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

    private(set) var microphones = DeviceRoute(direction: .input) {
        didSet {
            if microphones.current != oldValue.current { onMicrophoneChange(microphones.current) }
        }
    }

    private(set) var speakers = DeviceRoute(direction: .output) {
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
    @ObservationIgnored private let onMicrophoneChange: @MainActor (AudioDevice?) -> Void
    @ObservationIgnored private var scanner: DeviceScanner?
    @ObservationIgnored private var afterNextScan: [@MainActor () -> Void] = []

    init(
        store: UserDefaults = .standard,
        onSpeakerChange: @escaping @MainActor (AudioDevice?) -> Void,
        onMicrophoneChange: @escaping @MainActor (AudioDevice?) -> Void
    ) {
        self.store = store
        self.onSpeakerChange = onSpeakerChange
        self.onMicrophoneChange = onMicrophoneChange
        microphones.pick = store.string(forKey: Key.microphone)
        speakers.pick = store.string(forKey: Key.speaker)
    }

    func start() {
        scanner = DeviceScanner { [weak self] found in
            Task { @MainActor in self?.apply(found) }
        }
    }

    func refresh(after delay: DispatchTimeInterval = .milliseconds(80), onComplete: (@MainActor () -> Void)? = nil) {
        if let onComplete { afterNextScan.append(onComplete) }
        scanner?.refresh(after: delay)
    }

    private func apply(_ found: DeviceScanner.Found) {
        microphones.devices = found.microphones
        microphones.systemDefault = found.defaultMicrophone
        speakers.devices = found.speakers
        speakers.systemDefault = found.defaultSpeaker
        let callbacks = afterNextScan
        afterNextScan = []
        for callback in callbacks { callback() }
    }
}

// Reads the device list on its own queue whenever CoreAudio reports a change. Reading every device
// can take long with virtual and Bluetooth devices, and a switch fires a burst of events, so the
// events of a short moment make one read.
private final class DeviceScanner: Sendable {
    struct Found: Sendable {
        var microphones: [AudioDevice] = []
        var speakers: [AudioDevice] = []
        var defaultMicrophone: AudioDevice?
        var defaultSpeaker: AudioDevice?
    }

    private static let settle: DispatchTimeInterval = .milliseconds(80)

    private let queue = DispatchQueue(label: "sh.kagan.vocodr.devices")
    private let generation = Mutex(0)
    private let report: @Sendable (Found) -> Void

    init(report: @escaping @Sendable (Found) -> Void) {
        self.report = report
        queue.async { report(Self.read()) }
        for selector in [
            kAudioHardwarePropertyDevices, kAudioHardwarePropertyDefaultInputDevice,
            kAudioHardwarePropertyDefaultOutputDevice,
        ] {
            var address = HardwareProperty.address(selector)
            AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, queue) {
                [weak self] _, _ in self?.changed()
            }
        }
    }

    func refresh(after delay: DispatchTimeInterval = settle) {
        changed(after: delay)
    }

    private func changed(after delay: DispatchTimeInterval = settle) {
        let mine = generation.withLock {
            $0 += 1
            return $0
        }
        queue.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, generation.withLock({ $0 }) == mine else { return }
            report(Self.read())
        }
    }

    private static func read() -> Found {
        let all = HardwareProperty.deviceIDs().compactMap(HardwareProperty.device)
        return Found(
            microphones: all.filter { HardwareProperty.hasStreams($0.id, scope: kAudioObjectPropertyScopeInput) },
            speakers: all.filter { HardwareProperty.hasStreams($0.id, scope: kAudioObjectPropertyScopeOutput) },
            defaultMicrophone: HardwareProperty.defaultDevice(kAudioHardwarePropertyDefaultInputDevice),
            defaultSpeaker: HardwareProperty.defaultDevice(kAudioHardwarePropertyDefaultOutputDevice)
        )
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
        guard
            AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id) == noErr,
            id != kAudioObjectUnknown
        else { return nil }
        return device(id)
    }

    static func device(_ id: AudioDeviceID) -> AudioDevice? {
        guard let uid = string(id, kAudioDevicePropertyDeviceUID),
            let name = string(id, kAudioObjectPropertyName),
            !isHidden(id)
        else { return nil }
        return AudioDevice(id: id, uid: uid, name: name, transport: transport(id))
    }

    static func hasStreams(_ id: AudioDeviceID, scope: AudioObjectPropertyScope) -> Bool {
        var address = address(kAudioDevicePropertyStreams, scope: scope)
        var size: UInt32 = 0
        return AudioObjectGetPropertyDataSize(id, &address, 0, nil, &size) == noErr && size > 0
    }

    private static func transport(_ id: AudioDeviceID) -> AudioTransport {
        switch uint32(id, kAudioDevicePropertyTransportType) {
        case kAudioDeviceTransportTypeBuiltIn: .builtIn
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: .bluetooth
        default: .other
        }
    }

    private static func isHidden(_ id: AudioDeviceID) -> Bool {
        uint32(id, kAudioDevicePropertyIsHidden) ?? 0 != 0
    }

    private static func uint32(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> UInt32? {
        var address = address(selector)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    private static func string(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var address = address(selector)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }
}
