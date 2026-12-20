import SwiftUI
import VocodrCore

struct ModelsSettings: View {
    let library: ModelLibrary
    let dictation: Dictation
    let voice: Voice

    var body: some View {
        let inUse = library.inUse(dictation: dictation, voice: voice)
        Form {
            Section {
                ForEach(library.catalog.entries(of: .hearing)) { entry in
                    ModelRow(entry: entry, inUse: inUse, library: library, use: dictation.use)
                }
            } header: {
                NightHeader(text: "Hearing")
            }
            Section {
                ForEach(library.catalog.entries(of: .voice)) { entry in
                    ModelRow(entry: entry, inUse: inUse, library: library, use: voice.use) {
                        voice.playSample(of: entry)
                    }
                }
            } header: {
                NightHeader(text: "Voices")
            }
            Section {
                LabeledContent("Space used", value: Bytes.text(library.shelf.spaceUsed(catalog: library.catalog)))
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var state: ModelShelf.State {
        library.state(of: entry, inUse: inUse)
    }

    var body: some View {
        HStack(spacing: 10) {
            pick(state)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(entry.name)
                    if state == .active {
                        PedalTag(text: "In use")
                    }
                }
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
        .animation(reduceMotion ? nil : .default, value: state)
        .animation(reduceMotion ? nil : .default, value: justDownloaded)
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
        .contextMenu {
            if state == .downloaded {
                Button("Delete \(entry.name)…", role: .destructive) { confirmsDelete = true }
            }
        }
        .accessibilityActions {
            if state == .downloaded {
                Button("Delete \(entry.name)") { confirmsDelete = true }
            }
        }
        .confirmationDialog("Delete \(entry.name)?", isPresented: $confirmsDelete) {
            Button("Delete", role: .destructive) { try? library.delete(entry.id, inUse: inUse) }
        } message: {
            Text(
                "This frees \(Bytes.text(library.shelf.freedSize(byDeleting: entry, catalog: library.catalog))). You can download it again."
            )
        }
        .confirmationDialog("\(entry.name) needs the voice helper", isPresented: $confirmsHelper) {
            Button("Download \(Bytes.text(library.shelf.downloadSize(of: entry, catalog: library.catalog)))") {
                library.download(entry.id)
            }
        } message: {
            if let helper = library.needsHelper(entry) {
                Text(
                    "The helper runs this voice with Python and MLX. It takes \(Bytes.text(helper.size)) and is installed once, with uv."
                )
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

    // A row that can be downloaded shows its size on the button instead.
    private func onDisk(_ state: ModelShelf.State) -> String {
        switch state {
        case .downloaded, .active: Bytes.text(library.shelf.sizeOnDisk(of: entry, catalog: library.catalog))
        case .notDownloaded, .downloading: ""
        }
    }

    private func pick(_ state: ModelShelf.State) -> some View {
        Button {
            use(entry.id)
        } label: {
            PatchJack(isInUse: state == .active, isAvailable: state == .downloaded || state == .active)
        }
        .buttonStyle(.borderless)
        .disabled(state != .downloaded)
        .accessibilityLabel("Use \(entry.name)")
        .accessibilityAddTraits(state == .active ? .isSelected : [])
    }

    @ViewBuilder
    private func trailing(_ state: ModelShelf.State) -> some View {
        if justDownloaded {
            let image = Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
                .imageScale(.large)
                .accessibilityLabel("\(entry.name) downloaded")
            if reduceMotion {
                image
            } else {
                image.transition(.symbolEffect(.drawOn))
            }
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
                Text(
                    "Plug in · \(Bytes.text(library.shelf.downloadSize(of: entry, catalog: library.catalog)))"
                )
            }
            .controlSize(.small)
            .accessibilityLabel(
                "Download \(entry.name), \(Bytes.text(library.shelf.downloadSize(of: entry, catalog: library.catalog)))"
            )
        case .downloading(let fraction):
            DownloadProgress(entry: entry, fraction: fraction, library: library)
        case .downloaded, .active:
            if let playSample {
                Button("Play Sample", systemImage: "play.circle", action: playSample)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Play a sample of \(entry.name)")
            }
        }
    }
}

struct DownloadProgress: View {
    let entry: CatalogEntry
    let fraction: Double
    let library: ModelLibrary

    var body: some View {
        ProgressView(value: fraction) {
            EmptyView()
        } currentValueLabel: {
            Text(
                library.timeLeft[entry.id].map {
                    "\($0.formatted(.units(width: .abbreviated, maximumUnitCount: 1))) left"
                } ?? " ")
        }
        .progressViewStyle(CableProgressStyle())
        .frame(width: 120)
        .accessibilityLabel("Downloading \(entry.name)")
        Button("Cancel", systemImage: "xmark.circle.fill") { library.cancel(entry.id) }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            .accessibilityLabel("Cancel the download of \(entry.name)")
    }
}

enum Bytes {
    static func text(_ count: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: count, countStyle: .file)
    }
}
