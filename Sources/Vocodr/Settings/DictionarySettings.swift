import SwiftUI
import VocodrCore

struct DictionarySettings: View {
    private enum Field {
        case heard
        case replacement
    }

    let preferences: Preferences
    @State private var heard = ""
    @State private var replacement = ""
    @State private var problem: String?
    @FocusState private var focused: Field?

    var body: some View {
        Form {
            Section {
                HStack(spacing: 8) {
                    TextField("Heard", text: $heard, prompt: Text("e.g. vocoder, vocal"))
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                        .focused($focused, equals: .heard)
                        .onSubmit { focused = .replacement }
                    Image(systemName: "arrow.right")
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    TextField("Replacement", text: $replacement, prompt: Text("e.g. Vocodr"))
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                        .focused($focused, equals: .replacement)
                        .onSubmit {
                            if canAdd { addEntry() }
                        }
                    Button("Add", action: addEntry)
                        .disabled(!canAdd)
                }
                if let problem {
                    Text(problem)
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
                        row(entry)
                    }
                }
            } header: {
                NightHeader(text: "Words")
            }
        }
        .onChange(of: heard) { problem = nil }
        .onChange(of: replacement) { problem = nil }
    }

    private func row(_ entry: DictionaryEntry) -> some View {
        HStack(spacing: 10) {
            HStack(spacing: 10) {
                Text(entry.aliases.joined(separator: ", "))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Image(systemName: "arrow.right")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
                Text(entry.replacement)
                    .bold()
                    .lineLimit(1)
                    .layoutPriority(1)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(entry.aliases.joined(separator: ", ")) replaced with \(entry.replacement)")
            Spacer()
            Button("Edit \(entry.replacement)", systemImage: "pencil") {
                heard = entry.aliases.joined(separator: ", ")
                replacement = entry.replacement
                focused = .heard
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            Button("Remove \(entry.replacement)", systemImage: "minus.circle") {
                remove(entry.replacement)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
        }
        .contextMenu {
            ForEach(entry.aliases, id: \.self) { alias in
                Button("Remove alias \"\(alias)\"", role: .destructive) { remove(alias) }
            }
            Divider()
            Button("Remove \(entry.replacement)", role: .destructive) { remove(entry.replacement) }
        }
    }

    private var canAdd: Bool {
        !CustomDictionary.parseAliases(heard).isEmpty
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

    private func remove(_ term: String) {
        var dictionary = preferences.dictionary
        dictionary.remove(term: term)
        preferences.dictionary = dictionary
    }
}
