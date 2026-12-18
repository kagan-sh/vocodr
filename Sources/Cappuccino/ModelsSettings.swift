import CappuccinoCore
import SwiftUI

struct ModelsSettings: View {
    let library: ModelLibrary
    let dictation: Dictation
    let voice: Voice

    var body: some View {
        let inUse = Set([dictation.hearing?.id, voice.pick?.speaking].compactMap(\.self))
        Form {
            Section("Hearing") {
                ForEach(library.catalog.entries(of: .hearing)) { entry in
                    ModelRow(entry: entry, inUse: inUse, library: library, use: dictation.use)
                }
            }
            Section("Voices") {
                ForEach(library.catalog.entries(of: .voice)) { entry in
                    ModelRow(entry: entry, inUse: inUse, library: library, use: voice.use) {
                        voice.playSample(of: entry)
                    }
                }
            }
            Section {
                LabeledContent("Space used", value: Bytes.text(library.spaceUsed))
            }
        }
    }
}

private struct ModelRow: View {
    let entry: CatalogEntry
    let inUse: Set<String>
    let library: ModelLibrary
    let use: (String) -> Void
    var playSample: (() -> Void)?
    @State private var confirmsDelete = false
    @State private var confirmsHelper = false
    @State private var justDownloaded = false

    private var state: ModelShelf.State {
        library.state(of: entry, inUse: inUse)
    }

    var body: some View {
        HStack(spacing: 10) {
            pick(state)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.name)
                Text([entry.description, languages, onDisk(state)].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let failure = library.shelf.failure(of: entry.id) {
                    Text(failure)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }
            Spacer()
            trailing(state)
        }
        .animation(.default, value: state)
        .animation(.default, value: justDownloaded)
        .onChange(of: state) { old, new in
            guard case .downloading = old, new == .downloaded || new == .active else { return }
            justDownloaded = true
        }
        .task(id: justDownloaded) {
            guard justDownloaded else { return }
            try? await Task.sleep(for: .seconds(2))
            justDownloaded = false
        }
        .accessibilityElement(children: .contain)
        .confirmationDialog("Delete \(entry.name)?", isPresented: $confirmsDelete) {
            Button("Delete", role: .destructive) { try? library.delete(entry.id, inUse: inUse) }
        } message: {
            Text("This frees \(Bytes.text(entry.size)). You can download it again.")
        }
        .confirmationDialog("\(entry.name) needs the voice helper", isPresented: $confirmsHelper) {
            Button("Download \(Bytes.text(library.downloadSize(of: entry)))") { library.download(entry.id) }
        } message: {
            if let helper = library.needsHelper(entry) {
                Text("The helper runs this voice with Python and MLX. It takes \(Bytes.text(helper.size)) and is installed once, with uv.")
            }
        }
    }

    private var languages: String {
        switch entry.languages.count {
        case 0: ""
        case 1: Locale.current.localizedString(forLanguageCode: entry.languages[0]) ?? entry.languages[0]
        default: "\(entry.languages.count) languages"
        }
    }

    /// A row that can be downloaded shows its size on the button instead.
    private func onDisk(_ state: ModelShelf.State) -> String {
        switch state {
        case .downloaded, .active: Bytes.text(entry.size)
        case .notDownloaded, .downloading: ""
        }
    }

    private func pick(_ state: ModelShelf.State) -> some View {
        Button {
            use(entry.id)
        } label: {
            Image(systemName: state == .active ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(state == .active ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                .contentTransition(.symbolEffect(.replace))
                .imageScale(.large)
        }
        .buttonStyle(.borderless)
        .disabled(state != .downloaded)
        .accessibilityLabel("Use \(entry.name)")
        .accessibilityAddTraits(state == .active ? .isSelected : [])
    }

    @ViewBuilder
    private func trailing(_ state: ModelShelf.State) -> some View {
        if justDownloaded {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
                .imageScale(.large)
                .transition(.symbolEffect(.drawOn))
                .accessibilityLabel("\(entry.name) downloaded")
        } else {
            actions(state)
        }
    }

    @ViewBuilder
    private func actions(_ state: ModelShelf.State) -> some View {
        switch state {
        case .notDownloaded:
            Button {
                if library.needsHelper(entry) != nil { confirmsHelper = true } else { library.download(entry.id) }
            } label: {
                Label(Bytes.text(library.downloadSize(of: entry)), systemImage: "arrow.down.circle")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Download \(entry.name), \(Bytes.text(library.downloadSize(of: entry)))")
        case .downloading(let fraction):
            ProgressView(value: fraction) {
                EmptyView()
            } currentValueLabel: {
                Text(library.timeLeft[entry.id].map { "\($0.formatted(.units(width: .abbreviated, maximumUnitCount: 1))) left" } ?? " ")
            }
            .frame(width: 120)
            .accessibilityLabel("Downloading \(entry.name)")
            Button("Cancel", systemImage: "xmark.circle.fill") { library.cancel(entry.id) }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .accessibilityLabel("Cancel the download of \(entry.name)")
        case .downloaded, .active:
            if let playSample {
                Button("Play Sample", systemImage: "play.circle", action: playSample)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Play a sample of \(entry.name)")
            }
            Button("Delete", systemImage: "trash") { confirmsDelete = true }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .disabled(state == .active)
                .accessibilityLabel(state == .active ? "\(entry.name) is in use and can't be deleted" : "Delete \(entry.name)")
        }
    }
}

enum Bytes {
    static func text(_ count: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: count, countStyle: .file)
    }
}
