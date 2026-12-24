import Foundation

public enum SocketError: Error, LocalizedError, Equatable, Sendable {
    case nobodyListening
    case alreadyListening
    case failed(String)

    public var errorDescription: String? {
        switch self {
        case .nobodyListening: "The Vocodr app is not running."
        case .alreadyListening: "Another Vocodr app is already listening at the socket."
        case .failed(let reason): reason
        }
    }
}

/// One JSON line each way over a Unix socket that only this user can open (mode 0600).
public enum SocketServer {
    public static func listen(
        at path: String,
        handler: @escaping @Sendable (Request) async -> Response
    ) throws(SocketError) {
        if FileManager.default.fileExists(atPath: path) {
            if let fd = try? UnixSocket.connect(to: path) {
                close(fd)
                throw .alreadyListening
            }
            unlink(path)
        }
        let fd = try UnixSocket.make()
        do throws(SocketError) {
            guard try UnixSocket.withAddress(path, { bind(fd, $0, $1) }) == 0 else {
                throw UnixSocket.lastError("bind")
            }
            guard chmod(path, 0o600) == 0 else { throw UnixSocket.lastError("chmod") }
            guard Darwin.listen(fd, SOMAXCONN) == 0 else { throw UnixSocket.lastError("listen") }
        } catch {
            close(fd)
            throw error
        }
        Thread { acceptLoop(fd, handler: handler) }.start()
    }

    private static func acceptLoop(_ fd: Int32, handler: @escaping @Sendable (Request) async -> Response) {
        while true {
            let client = accept(fd, nil, nil)
            guard client >= 0 else {
                if errno == EINTR || errno == ECONNABORTED { continue }
                return
            }
            // Its own thread: a client that never sends must not hold up the others, and a blocking
            // read must not take one of Swift's few shared threads.
            Thread { serve(client, handler: handler) }.start()
        }
    }

    private static func serve(_ client: Int32, handler: @escaping @Sendable (Request) async -> Response) {
        UnixSocket.setTimeout(client)
        let request = try? JSONDecoder().decode(Request.self, from: UnixSocket.readLine(from: client))
        Task {
            let response = if let request { await handler(request) } else { Response.refused("bad request") }
            if let data = try? JSONEncoder().encode(response) {
                try? UnixSocket.write(data + [UInt8(ascii: "\n")], to: client)
            }
            close(client)
        }
    }
}

public enum SocketClient {
    public static func send(_ request: Request, to path: String) throws(SocketError) -> Response {
        let fd = try UnixSocket.connect(to: path)
        defer { close(fd) }
        UnixSocket.setTimeout(fd, seconds: request.timeoutSeconds)
        guard let data = try? JSONEncoder().encode(request) else { throw .failed("could not encode the request") }
        try UnixSocket.write(data + [UInt8(ascii: "\n")], to: fd)
        guard let response = try? JSONDecoder().decode(Response.self, from: UnixSocket.readLine(from: fd)) else {
            throw .failed("the app sent no answer")
        }
        return response
    }
}

package enum UnixSocket {
    private static let maxLine = 1 << 20

    package static func make() throws(SocketError) -> Int32 {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw lastError("socket") }
        var on: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        return fd
    }

    package static func connect(to path: String) throws(SocketError) -> Int32 {
        let fd = try make()
        let connected: Bool
        do throws(SocketError) {
            connected = try withAddress(path) { Darwin.connect(fd, $0, $1) } == 0
        } catch {
            close(fd)
            throw error
        }
        guard connected else {
            close(fd)
            throw .nobodyListening
        }
        return fd
    }

    package static func withAddress(
        _ path: String,
        _ body: (UnsafePointer<sockaddr>, socklen_t) -> Int32
    ) throws(SocketError) -> Int32 {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        guard bytes.count < MemoryLayout.size(ofValue: address.sun_path) else {
            throw .failed("socket path is over \(MemoryLayout.size(ofValue: address.sun_path) - 1) bytes: \(path)")
        }
        withUnsafeMutableBytes(of: &address.sun_path) { buffer in
            buffer.copyBytes(from: bytes)
            buffer[bytes.count] = 0
        }
        let size = socklen_t(MemoryLayout<sockaddr_un>.size)
        address.sun_len = UInt8(size)
        return withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { body($0, size) }
        }
    }

    package static func setTimeout(_ fd: Int32, seconds: Int = 5) {
        var timeout = timeval(tv_sec: seconds, tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
    }

    package static func write(_ data: Data, to fd: Int32) throws(SocketError) {
        var offset = 0
        while offset < data.count {
            let written = data[offset...].withUnsafeBytes { Darwin.write(fd, $0.baseAddress, $0.count) }
            if written < 0, errno == EINTR { continue }
            guard written > 0 else { throw lastError("write") }
            offset += written
        }
    }

    /// Reads up to a newline or the end of the stream.
    package static func readLine(from fd: Int32) throws(SocketError) -> Data {
        var line = Data()
        var chunk = [UInt8](repeating: 0, count: 4096)
        while line.count < maxLine {
            let count = read(fd, &chunk, chunk.count)
            if count < 0, errno == EINTR { continue }
            guard count >= 0 else { throw lastError("read") }
            guard count > 0 else { break }
            if let newline = chunk[..<count].firstIndex(of: UInt8(ascii: "\n")) {
                line.append(contentsOf: chunk[..<newline])
                break
            }
            line.append(contentsOf: chunk[..<count])
        }
        return line
    }

    package static func lastError(_ call: String) -> SocketError {
        .failed("\(call): \(String(cString: strerror(errno)))")
    }
}
