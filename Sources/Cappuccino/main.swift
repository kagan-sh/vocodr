import Foundation

let arguments = CommandLine.arguments
if arguments.count == 3, arguments[1] == "--transcribe" {
    do {
        print(try await FileTranscription.run(URL(filePath: arguments[2])))
    } catch {
        FileHandle.standardError.write(Data("\(error)\n".utf8))
        exit(1)
    }
} else {
    CappuccinoApp.main()
}
