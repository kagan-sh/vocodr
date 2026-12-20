import SwiftUI
import VocodrCore

struct DictionarySettings: View {
    @Bindable var preferences: Preferences
    @State private var heard = ""
    @State private var replacement = ""
    @State private var problem: String?

    var body: some View {
        Form {
            Section {
                HStack(spacing: 8) {
                    TextField("Heard", text: $heard, prompt: Text("e.g. vocoder, vocal"))
                        .textFieldStyle(.roundedBorder)
                        .onSubmit(addEntry)
                    Image(systemName: "arrow.right")
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    TextField("Replacement", text: $replacement, prompt: Text("e.g. Vocodr"))
                        .textFieldStyle(.roundedBorder)
                        .onSubmit(addEntry)
                    Button("Add", action: addEntry)
                        .disabled(!canAdd)
                }
                if let problem {
                    Text(problem)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            } header: {
                NightHeader(text: "Add Replacement")
            } footer: {
                Text("Separate multiple heard spellings with commas. Matches whole words, ignoring case.")
                    .foregroundStyle(.secondary)
            }

            Section {
                if preferences.dictionary.entries.isEmpty {
                    Text("No custom words yet. Add words Vocodr often mishears, or run `vocodr dict add`.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(preferences.dictionary.entries) { entry in
                        HStack(spacing: 10) {
                            Text(entry.aliases.joined(separator: ", "))
                                .foregroundStyle(.secondary)
                            Image(systemName: "arrow.right")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                                .accessibilityHidden(true)
                            Text(entry.replacement)
                                .fontWeight(.medium)
                            Spacer()
                            Button("Remove", systemImage: "minus.circle") {
                                remove(entry.replacement)
                            }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.borderless)
                            .foregroundStyle(.secondary)
                            .accessibilityLabel("Remove \(entry.replacement)")
                        }
                    }
                }
            } header: {
                NightHeader(text: "Words")
            }
        }
    }

    private var canAdd: Bool {
        !heard.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !replacement.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func addEntry() {
        var dictionary = preferences.dictionary
        do {
            try dictionary.add(aliases: CustomDictionary.parseAliases(heard), replacement: replacement)
            preferences.dictionary = dictionary
            heard = ""
            replacement = ""
            problem = nil
        } catch {
            problem = error.message
        }
    }

    private func remove(_ replacement: String) {
        var dictionary = preferences.dictionary
        dictionary.remove(term: replacement)
        preferences.dictionary = dictionary
    }
}
