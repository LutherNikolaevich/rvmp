import Darwin
import Foundation

enum RVMPPaths {
    static var supportDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library")
            .appendingPathComponent("Application Support")
            .appendingPathComponent("rvmp", isDirectory: true)
    }

    static var socketURL: URL {
        supportDirectory.appendingPathComponent("control.sock")
    }

    static var pidFileURL: URL {
        supportDirectory.appendingPathComponent("rvmp.pid")
    }

    static var lockFileURL: URL {
        supportDirectory.appendingPathComponent("rvmp.lock")
    }

    static var logFileURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library")
            .appendingPathComponent("Logs")
            .appendingPathComponent("rvmp.log")
    }
}

enum ControlServerError: Error {
    case socketFailed
    case bindFailed
    case listenFailed
}

final class ControlServer: @unchecked Sendable {
    typealias CommandHandler = @Sendable (String) -> ControlReply

    private let socketPath: String
    private let queue = DispatchQueue(label: "rvmp.control")
    private let handler: CommandHandler
    private let onStop: @Sendable () -> Void
    private var serverFD: Int32 = -1
    private var readSource: DispatchSourceRead?
    private var sourceResumed = false
    private static let maxCommandSize = 1024

    init(
        handler: @escaping CommandHandler,
        onStop: @escaping @Sendable () -> Void
    ) throws {
        self.handler = handler
        self.onStop = onStop
        self.socketPath = RVMPPaths.socketURL.path
        let directory = RVMPPaths.socketURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        _ = socketPath.withCString { unlink($0) }

        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw ControlServerError.socketFailed }
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let pathBytes = Array(socketPath.utf8)
        let pathCapacity = MemoryLayout.size(ofValue: address.sun_path)
        guard pathBytes.count < pathCapacity else {
            close(fd)
            throw ControlServerError.bindFailed
        }
        withUnsafeMutableBytes(of: &address.sun_path) { raw in
            raw.copyBytes(from: pathBytes)
            raw[pathBytes.count] = 0
        }
        let addressLength = socklen_t(MemoryLayout<sockaddr_un>.size)
        let bindResult = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { socketAddress in
                bind(fd, socketAddress, addressLength)
            }
        }
        guard bindResult == 0 else {
            close(fd)
            throw ControlServerError.bindFailed
        }
        guard listen(fd, 8) == 0 else {
            close(fd)
            _ = socketPath.withCString { unlink($0) }
            throw ControlServerError.listenFailed
        }
        self.serverFD = fd
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        source.setEventHandler { [weak self] in
            self?.acceptConnection()
        }
        source.setCancelHandler {
            close(fd)
        }
        self.readSource = source
    }

    func start() {
        guard !sourceResumed else { return }
        sourceResumed = true
        readSource?.resume()
    }

    func stop() {
        guard let source = readSource else { return }
        readSource = nil
        if sourceResumed {
            source.cancel()
        } else {
            source.resume()
            source.cancel()
        }
        _ = socketPath.withCString { unlink($0) }
    }

    private func acceptConnection() {
        let clientFD = accept(serverFD, nil, nil)
        guard clientFD >= 0 else { return }
        defer { close(clientFD) }
        var timeout = timeval(tv_sec: 2, tv_usec: 0)
        let timeoutSize = socklen_t(MemoryLayout<timeval>.size)
        _ = setsockopt(clientFD, SOL_SOCKET, SO_RCVTIMEO, &timeout, timeoutSize)
        _ = setsockopt(clientFD, SOL_SOCKET, SO_SNDTIMEO, &timeout, timeoutSize)
        guard let line = readLine(from: clientFD) else { return }
        let reply = handler(line)
        send(reply.text + "\n", to: clientFD)
        if reply.shouldStop {
            stop()
            onStop()
        }
    }

    private func readLine(from fd: Int32) -> String? {
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 512)
        while data.count < Self.maxCommandSize {
            let remaining = Self.maxCommandSize - data.count
            let count = buffer.withUnsafeMutableBytes { raw -> Int in
                guard let base = raw.baseAddress else { return 0 }
                return recv(fd, base, min(raw.count, remaining), 0)
            }
            if count > 0 {
                data.append(contentsOf: buffer[0..<count])
                if data.contains(0x0A) {
                    break
                }
            } else if count == 0 {
                break
            } else if errno == EINTR {
                continue
            } else {
                break
            }
        }
        guard !data.isEmpty else { return nil }
        if let newline = data.firstIndex(of: 0x0A) {
            data = Data(data[..<newline])
        }
        return String(decoding: data, as: UTF8.self)
    }

    private func send(_ text: String, to fd: Int32) {
        let data = Data(text.utf8)
        data.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return }
            var offset = 0
            while offset < raw.count {
                let count = write(fd, base.advanced(by: offset), raw.count - offset)
                if count > 0 {
                    offset += count
                } else if count < 0 && errno == EINTR {
                    continue
                } else {
                    break
                }
            }
        }
    }
}
