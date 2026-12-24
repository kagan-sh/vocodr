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
            if preferences.look == .pill, preferences.pillPosition != nil {
                LabeledContent {
                    Button("Reset Pill Position") { preferences.pillPosition = nil }
                } label: {
                    Text("Pill position")
                    Text("Double-click the pill to recenter it too")
                }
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
                Picker("Colour", selection: $preferences.squareColor) {
                    ForEach(SquareColor.allCases, id: \.self) { color in
                        Text(color.title).tag(color)
                    }
                }
                Picker("Size", selection: $preferences.squareSize) {
                    ForEach(SquareSize.allCases, id: \.self) { size in
                        Text(size.title).tag(size)
                    }
                }
                Toggle(isOn: $preferences.squareShowsWords) {
                    Text("Show your words")
                    Text("On its little screen, while you talk")
                }
            }
        }
    }
}
