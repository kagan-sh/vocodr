import Foundation

public enum ModelFetchError: LocalizedError, Equatable {
    case badHash(String)
    case http(Int, String)

    public var errorDescription: String? {
        switch self {
        case .badHash(let path): "\(path) did not match its checksum and was deleted. Try again."
        case .http(let status, let path): "The download of \(path) failed (HTTP \(status))."
        }
    }

    /// A busy or failing server may answer the next try.
    var isPassing: Bool {
        guard case .http(let status, _) = self else { return false }
        return status == 429 || status >= 500
    }
}

/// Downloads one pinned file into `<file>.partial`, writing it as it arrives, so a cancel, a quit or a
/// lost connection resumes where it stopped. A dropped connection is tried again a few times before
/// the download fails. The file takes its real name only after its sha256 matches.
public enum ModelFetch {
    private static let attempts = 4
    private static let reportEvery: Duration = .milliseconds(100)

    public static func fetch(
        _ file: PinnedFile, from url: URL, to destination: URL, received: @Sendable (Int64) async -> Void
    ) async throws {
        let files = FileManager.default
        try files.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        let partial = destination.appendingPathExtension("partial")
        if !files.fileExists(atPath: partial.path(percentEncoded: false)) {
            files.createFile(atPath: partial.path(percentEncoded: false), contents: nil)
        }
        let handle = try FileHandle(forWritingTo: partial)
        defer { try? handle.close() }
        var offset = Int64(try handle.seekToEnd())
        if offset > file.size {
            try handle.truncate(atOffset: 0)
            offset = 0
        }
        await received(offset)
        var failures = 0
        while offset < file.size {
            try Task.checkCancellation()
            let before = offset
            do {
                var request = URLRequest(url: url)
                request.setValue("bytes=\(offset)-", forHTTPHeaderField: "Range")
                var reported = ContinuousClock.now
                for try await event in Receiver.events(for: request, path: file.path) {
                    switch event {
                    case .fromStart:
                        try handle.truncate(atOffset: 0)
                        offset = 0
                    case .body(let data):
                        guard offset + Int64(data.count) <= file.size else {
                            try? files.removeItem(at: partial)
                            throw ModelFetchError.badHash(file.path)
                        }
                        try handle.write(contentsOf: data)
                        offset += Int64(data.count)
                    }
                    if ContinuousClock.now - reported >= reportEvery {
                        reported = .now
                        await received(offset)
                    }
                }
                await received(offset)
                if offset < file.size { throw URLError(.networkConnectionLost) }
            } catch {
                try Task.checkCancellation()
                if let error = error as? ModelFetchError, !error.isPassing { throw error }
                failures = offset > before ? 1 : failures + 1
                guard failures < attempts else { throw error }
                try await Task.sleep(for: .seconds(1 << failures))
            }
        }
        try Task.checkCancellation()
        try handle.close()
        guard FileHash.matches(partial, file) else {
            try? files.removeItem(at: partial)
            throw ModelFetchError.badHash(file.path)
        }
        try Task.checkCancellation()
        try? files.removeItem(at: destination)
        try files.moveItem(at: partial, to: destination)
    }
}

// One ranged request's body, as it arrives.
private final class Receiver: NSObject, URLSessionDataDelegate, Sendable {
    enum Event: Sendable {
        /// The server sent the whole file, not the range: start the file again.
        case fromStart
        case body(Data)
    }

    private let continuation: AsyncThrowingStream<Event, any Error>.Continuation
    private let path: String

    private init(_ continuation: AsyncThrowingStream<Event, any Error>.Continuation, path: String) {
        self.continuation = continuation
        self.path = path
    }

    static func events(for request: URLRequest, path: String) -> AsyncThrowingStream<Event, any Error> {
        let (events, continuation) = AsyncThrowingStream.makeStream(of: Event.self)
        let task = URLSession.shared.dataTask(with: request)
        task.delegate = Receiver(continuation, path: path)
        continuation.onTermination = { _ in task.cancel() }
        task.resume()
        return events
    }

    func urlSession(
        _ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
        completionHandler: @escaping @Sendable (URLSession.ResponseDisposition) -> Void
    ) {
        switch (response as? HTTPURLResponse)?.statusCode ?? 0 {
        case 206:
            completionHandler(.allow)
        case 200:
            continuation.yield(.fromStart)
            completionHandler(.allow)
        case let status:
            continuation.finish(throwing: ModelFetchError.http(status, path))
            completionHandler(.cancel)
        }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        continuation.yield(.body(data))
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        continuation.finish(throwing: error)
    }
}
