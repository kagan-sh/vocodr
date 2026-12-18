/// Which audio device to use. A saved pick is kept even while its device is gone,
/// so it is used again when the device comes back.
public enum DeviceChoice {
    public static func resolve(pick: String?, present: [String], systemDefault: String?) -> String? {
        guard let pick, present.contains(pick) else { return systemDefault }
        return pick
    }
}
