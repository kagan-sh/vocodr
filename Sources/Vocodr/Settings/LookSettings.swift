import SwiftUI
import VocodrCore

struct LookSettings: View {
    @Bindable var preferences: Preferences

    var body: some View {
        Section {
            Picker("Show Vocodr as", selection: $preferences.look) {
                Text("Pill").tag(Look.pill)
                Text("Floating square").tag(Look.square)
            }
            if preferences.look == .square {
                Toggle(isOn: $preferences.squareStaysOnScreen) {
                    Text("Keep it on screen")
                    Text("When off, it leaves after each reply")
                }
                Picker("Mood", selection: $preferences.squareMood) {
                    Text("Lively").tag(SquareMood.lively)
                    Text("Calm").tag(SquareMood.calm)
                }
                Toggle(isOn: $preferences.squareShowsWords) {
                    Text("Show words beside it")
                    Text("Errors, the send countdown and mute always show")
                }
            }
        }
    }
}
