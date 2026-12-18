import Foundation
import Synchronization

/// One file over HTTP on 127.0.0.1, for download tests. It records each request's Range header.
final class FixtureServer: Sendable {
    enum Behaviour: Sendable {
        case servesRanges
        /// Sends the whole file with 200, whatever range was asked for.
        case ignoresRanges
        case answers(status: Int)
        /// The first answer stops after this many bytes, held long enough for the client to take them;
        /// later answers serve ranges.
        case dropsFirstAfter(bytes: Int)
    }

    let body: Data
    let url: URL
    private let behaviour: Behaviour
    private let socket: Int32
    private let ranges = Mutex<[String?]>([])

    var requestedRanges: [String?] { ranges.withLock { $0 } }

    init(body: Data, behaviour: Behaviour = .servesRanges) throws {
        self.body = body
        self.behaviour = behaviour
        let socket = Darwin.socket(AF_INET, SOCK_STREAM, 0)
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        address.sin_port = 0
        var size = socklen_t(MemoryLayout<sockaddr_in>.size)
        let bound = withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(socket, $0, size) == 0 && listen(socket, 8) == 0 && getsockname(socket, $0, &size) == 0
            }
        }
        guard bound else {
            close(socket)
            throw POSIXError(.EADDRNOTAVAIL)
        }
        self.socket = socket
        url = URL(string: "http://127.0.0.1:\(UInt16(bigEndian: address.sin_port))/model.bin") ?? URL(filePath: "/")
        Thread { [self] in acceptLoop() }.start()
    }

    deinit {
        shutdown(socket, SHUT_RDWR)
        close(socket)
    }

    private func acceptLoop() {
        while true {
            let client = accept(socket, nil, nil)
            guard client >= 0 else { return }
            Thread { [self] in serve(client) }.start()
        }
    }

    private func serve(_ client: Int32) {
        defer { close(client) }
        var request = Data()
        var chunk = [UInt8](repeating: 0, count: 4096)
        while !request.contains("\r\n\r\n".utf8) {
            let count = read(client, &chunk, chunk.count)
            guard count > 0 else { return }
            request.append(contentsOf: chunk[..<count])
        }
        let range = String(decoding: request, as: UTF8.self).split(separator: "\r\n")
            .first { $0.lowercased().hasPrefix("range:") }
            .map { $0.dropFirst("range:".count).trimmingCharacters(in: .whitespaces) }
        let index = ranges.withLock {
            $0.append(range)
            return $0.count - 1
        }
        let start = range.flatMap { Int($0.dropFirst("bytes=".count).dropLast()) } ?? 0
        switch (behaviour, index) {
        case (.answers(let status), _):
            send(client, "HTTP/1.1 \(status) Fixture\r\nContent-Length: 0\r\nConnection: close\r\n\r\n", Data())
        case (.ignoresRanges, _):
            send(client, header(200, length: body.count), body)
        case (.dropsFirstAfter(let bytes), 0):
            send(client, header(200, length: body.count), body.prefix(bytes))
            Thread.sleep(forTimeInterval: 0.3)
        default:
            let rest = body[start...]
            send(
                client,
                header(
                    206, length: rest.count, extra: "Content-Range: bytes \(start)-\(body.count - 1)/\(body.count)\r\n"),
                rest
            )
        }
    }

    private func header(_ status: Int, length: Int, extra: String = "") -> String {
        "HTTP/1.1 \(status) Fixture\r\nContent-Length: \(length)\r\n\(extra)Connection: close\r\n\r\n"
    }

    private func send(_ client: Int32, _ header: String, _ body: Data) {
        let data = Data(header.utf8) + body
        var offset = 0
        while offset < data.count {
            let written = data[offset...].withUnsafeBytes { write(client, $0.baseAddress, $0.count) }
            guard written > 0 else { return }
            offset += written
        }
    }
}
