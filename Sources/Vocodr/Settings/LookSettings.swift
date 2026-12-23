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
                    Text("When off, it hops off the screen while nothing happens")
                }
                Picker("Mood", selection: $preferences.squareMood) {
                    Text("Lively").tag(SquareMood.lively)
                    Text("Calm").tag(SquareMood.calm)
                }
                Toggle(isOn: $preferences.squareShowsWords) {
                    Text("Show your words")
                    Text("On its little screen, while you talk")
                }
            }
        }
    }
}
