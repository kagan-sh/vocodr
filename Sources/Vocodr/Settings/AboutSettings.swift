import SwiftUI
import VocodrCore

struct AboutSettings: View {
    let catalog: Catalog
    @Environment(\.colorScheme) private var colorScheme
    private let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
    private let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"

    var body: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .frame(width: 64, height: 64)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Vocodr").font(.title2.weight(.semibold))
                        Text("Version \(version) (\(build))").foregroundStyle(.secondary)
                    }
                }
                .accessibilityElement(children: .combine)
                Text(
                    """
                    Talk to any AI on your Mac, and hear it back. Hold a key and speak into any coding agent, chat \
                    box or text field. Agents that know Vocodr answer out loud. Your voice stays on this Mac: the \
                    models that listen and speak run here.
                    """)
                HStack(spacing: 16) {
                    ForEach(Self.links, id: \.title) { link in
                        if let url = URL(string: link.address) { Link(link.title, destination: url) }
                    }
                }
                .foregroundStyle(linkColor)
            }
            Section {
                license("FluidAudio", project: "https://github.com/FluidInference/FluidAudio", license: "Apache-2.0")
                license("Sparkle", project: "https://sparkle-project.org", license: "MIT")
                ForEach(catalog.models.filter { !$0.sources.isEmpty }) { entry in
                    license(
                        entry.name, project: "https://huggingface.co/\(entry.sources[0].repo)", license: entry.license)
                }
            } header: {
                NightHeader(text: "Licenses")
            }
        }
    }

    private static let links = [
        (title: "Website", address: "https://vocodr.app/"),
        (title: "Guide", address: "https://github.com/kagan-sh/vocodr/blob/main/docs/guide.md"),
        (title: "Source Code", address: "https://github.com/kagan-sh/vocodr"),
    ]

    private var linkColor: Color { colorScheme == .dark ? Pedal.ember : Pedal.inkEmber }

    private static let licenseURLs = [
        "Apache-2.0": "https://www.apache.org/licenses/LICENSE-2.0",
        "CC-BY-4.0": "https://creativecommons.org/licenses/by/4.0/",
        "MIT": "https://opensource.org/license/mit",
    ]

    private func license(_ name: String, project: String, license: String) -> some View {
        LabeledContent(name) {
            HStack {
                if let url = URL(string: project) {
                    Link("Project", destination: url)
                        .accessibilityLabel("\(name) project page")
                }
                if let url = Self.licenseURLs[license].flatMap(URL.init(string:)) {
                    Link(license, destination: url)
                        .accessibilityLabel("\(name) license, \(license)")
                }
            }
            .foregroundStyle(linkColor)
        }
    }
}
