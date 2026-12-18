import CappuccinoCore
import SwiftUI

/// "System Default (<name>)" first, then each device. Used by the menu and by Settings. The name is
/// the device System Default really uses, which for a microphone may stand in for a Bluetooth default.
struct DevicePicker: View {
    let title: String
    let route: DeviceRoute
    @Binding var selection: String?

    var body: some View {
        Picker(title, selection: $selection) {
            Text("System Default (\(route.defaultChoice?.name ?? "none"))").tag(String?.none)
            ForEach(route.devices) { device in
                Text(device.name).tag(Optional(device.uid))
            }
        }
    }
}

struct VoiceQualityPicker: View {
    @Bindable var preferences: Preferences

    var body: some View {
        Picker("Voice Quality", selection: $preferences.voiceSteps) {
            ForEach(Preferences.voiceStepChoices, id: \.self) { steps in
                Text(label(steps)).tag(steps)
            }
        }
    }

    private func label(_ steps: Int) -> String {
        switch steps {
        case Preferences.voiceStepChoices.first: "\(steps) steps (fastest)"
        case Preferences.voiceStepChoices.last: "\(steps) steps (cleanest)"
        default: "\(steps) steps"
        }
    }
}
