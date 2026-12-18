import SwiftUI
import VocodrCore

/// "System Default (<name>)" first, then each device, named as System Default really resolves it (a
/// microphone may stand in for a Bluetooth default). In the menu, `showsCurrent` puts the device under the title.
struct DevicePicker: View {
    let title: String
    let route: DeviceRoute
    @Binding var selection: String?
    var showsCurrent = false

    var body: some View {
        Picker(selection: $selection) {
            Text("System Default (\(route.defaultChoice?.name ?? "none"))").tag(String?.none)
            ForEach(route.devices) { device in
                Text(device.name).tag(Optional(device.uid))
            }
        } label: {
            Text(title)
            if showsCurrent, let current = route.current {
                Text(DeviceChoice.shortName(current.name))
            }
        }
    }
}
