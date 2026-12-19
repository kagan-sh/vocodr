import SwiftUI
import VocodrCore

/// One hearing model and one voice. The hearing model's download already started at launch; a voice
/// run by the Python helper needs uv first, which Vocodr can install itself.
struct ModelsStep: View {
    private static let quickVoice = "kokoro-heart"
    let setup: SetupPresenter

    var body: some View {
        let library = setup.library
        let catalog = library.catalog
        let inUse = Set([setup.dictation.hearing?.id, setup.voice.pick?.speaking].compactMap(\.self))
        VStack(alignment: .leading, spacing: 10) {
            StepHeader(
                step: .models, title: "Get a hearing model and a voice",
                lead: "They run on this Mac, so they download once. You can change them later in Settings › Models.")
            if let hearing = catalog.entry(setup.preferences.hearingModel) {
                SetupCard {
                    SetupModelRow(
                        entry: hearing, kind: "hearing", choices: catalog.entries(of: .hearing), library: library,
                        inUse: inUse, canDownload: true, choose: setup.dictation.use)
                }
            }
            if let voice = catalog.entry(setup.preferences.voiceModel) {
                let needsUV = library.needsHelper(voice) != nil && setup.uv.state != .found
                SetupCard {
                    VStack(alignment: .leading, spacing: 12) {
                        SetupModelRow(
                            entry: voice, kind: "voice", choices: catalog.entries(of: .voice), library: library,
                            inUse: inUse, canDownload: !needsUV, choose: setup.voice.use)
                        if needsUV {
                            Divider()
                            UVRow(voice: voice, uv: setup.uv)
                        }
                    }
                }
                if voice.id != Self.quickVoice, !library.isReady(voice), let quick = catalog.entry(Self.quickVoice) {
                    HStack {
                        let size = library.downloadSize(of: quick)
                        Text(
                            "Quick start: \(quick.name) · "
                                + (size > 0 ? "\(Bytes.text(size)) · no extra install" : "already downloaded")
                        )
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        Spacer()
                        Button("Use \(quick.name)") {
                            setup.voice.use(quick.id)
                            library.download(quick.id)
                        }
                    }
                }
            }
        }
        .onAppear { setup.uv.refresh() }
    }
}

private struct SetupModelRow: View {
    let entry: CatalogEntry
    let kind: String
    let choices: [CatalogEntry]
    let library: ModelLibrary
    let inUse: Set<String>
    let canDownload: Bool
    let choose: @MainActor (String) -> Void

    var body: some View {
        let state = library.state(of: entry, inUse: inUse)
        let ready = state == .downloaded || state == .active
        HStack(spacing: 12) {
            PatchJack(isInUse: ready, isAvailable: true)
            VStack(alignment: .leading, spacing: 2) {
                Picker(selection: Binding(get: { entry.id }, set: { choose($0) })) {
                    ForEach(choices) { choice in
                        Text(choice.name).tag(choice.id)
                    }
                } label: {
                    Text(kind.capitalized)
                }
                .labelsHidden()
                .fixedSize()
                .accessibilityLabel("\(kind.capitalized) model")
                let failure = library.shelf.failure(of: entry.id)
                Text(failure ?? detail(ready: ready))
                    .font(.caption)
                    .foregroundStyle(failure == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.red))
            }
            Spacer()
            switch state {
            case .notDownloaded:
                Button("Download · \(Bytes.text(library.downloadSize(of: entry)))") { library.download(entry.id) }
                    .disabled(!canDownload)
            case .downloading(let fraction):
                DownloadProgress(entry: entry, fraction: fraction, library: library)
            case .downloaded, .active:
                Label("Ready", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            }
        }
    }

    private func detail(ready: Bool) -> String {
        let size = ready ? library.sizeOnDisk(of: entry) : library.downloadSize(of: entry)
        return [entry.description, "\(kind) · \(Bytes.text(size))"].joined(separator: " · ")
    }
}

// uv installs the voice helper's Python. Vocodr fetches its own pinned copy; a uv the user can rewrite never counts.
private struct UVRow: View {
    let voice: CatalogEntry
    let uv: UVInstall

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                Image(systemName: "shippingbox")
                    .font(.title3)
                    .frame(width: 22)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(voice.name) is installed with uv").fontWeight(.semibold)
                    Text("uv \(UV.version) from Astral · \(Bytes.text(UV.archive.size)) · kept in Vocodr's folder")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                switch uv.state {
                case .missing, .found:
                    Button("Install uv") { uv.install() }
                        .buttonStyle(.borderedProminent)
                case .installing(let fraction):
                    ProgressView(value: fraction)
                        .progressViewStyle(CableProgressStyle())
                        .frame(width: 120)
                        .accessibilityLabel("Installing uv")
                case .failed:
                    Button("Try Again") { uv.install() }
                }
            }
            if case .failed(let reason) = uv.state {
                Text("\(reason) Check the connection and try again.")
                    .font(.caption)
                    .foregroundStyle(.red)
                    .textSelection(.enabled)
            }
        }
    }
}
