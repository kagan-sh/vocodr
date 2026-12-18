/// How a device is connected to the Mac.
public enum AudioTransport: Sendable {
    case builtIn
    case bluetooth
    case other
}

/// Which audio device to use. A saved pick is kept even while its device is gone,
/// so it is used again when the device comes back.
public enum DeviceChoice {
    public struct Candidate: Equatable, Sendable {
        public let uid: String
        public let transport: AudioTransport

        public init(uid: String, transport: AudioTransport) {
            self.uid = uid
            self.transport = transport
        }
    }

    public static func speaker(pick: String?, present: [Candidate], systemDefault: String?) -> String? {
        guard let pick, present.contains(where: { $0.uid == pick }) else { return systemDefault }
        return pick
    }

    /// Opening a Bluetooth headset's microphone switches it to call quality, which takes seconds and
    /// dulls everything it plays. So with no pick, a built-in microphone stands in for a Bluetooth
    /// default. A Bluetooth microphone the person picked is used as picked.
    public static func microphone(pick: String?, present: [Candidate], systemDefault: String?) -> String? {
        let chosen = speaker(pick: pick, present: present, systemDefault: systemDefault)
        guard chosen != pick,
            present.first(where: { $0.uid == chosen })?.transport == .bluetooth,
            let builtIn = present.first(where: { $0.transport == .builtIn })
        else { return chosen }
        return builtIn.uid
    }
}

extension DeviceChoice {
    private static let shortNameLength = 24

    public static func shortName(_ name: String) -> String {
        var short = name
        if let owner = short.firstRange(of: #/^[^ ]+['’]s /#) { short.removeSubrange(owner) }
        if let kind = short.firstRange(of: #/ (Microphone|Speakers?)$/#) { short.removeSubrange(kind) }
        guard short.count > shortNameLength else { return short }
        var cut = short.prefix(shortNameLength - 1)
        while cut.last == " " { cut.removeLast() }
        return cut + "…"
    }
}
