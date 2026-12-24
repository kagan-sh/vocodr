import Foundation

ModelLibrary.forbidUnpinnedDownloads()
let arguments = CommandLine.arguments
do {
    switch (arguments.dropFirst().first, arguments.count) {
    case ("--transcribe", 3), ("--transcribe", 4):
        print(
            try await FileTranscription.run(
                URL(filePath: arguments[2]), hearing: arguments.count == 4 ? arguments[3] : nil))
    case ("--speak", 5):
        let timing = try await FileSpeech.run(voice: arguments[2], text: arguments[3], to: URL(filePath: arguments[4]))
        print(
            "load \(timing.load), first sound \(timing.firstSound), \(String(format: "%.2f", timing.audioSeconds)) s of audio in \(timing.making)"
        )
    default:
        #if DEBUG
            if Headless.isActive {
                await Headless.run()
            }
        #endif
        VocodrApp.main()
    }
} catch {
    FileHandle.standardError.write(Data("\(error)\n".utf8))
    exit(1)
}
