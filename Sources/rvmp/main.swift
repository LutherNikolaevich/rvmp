import Darwin
import Foundation

func currentExecutableURL() -> URL {
    if let url = Bundle.main.executableURL {
        return url
    }
    let raw = CommandLine.arguments.first ?? "rvmp"
    if raw.hasPrefix("/") {
        return URL(fileURLWithPath: raw)
    }
    return URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        .appendingPathComponent(raw)
        .standardizedFileURL
}

func runningDaemonPid() -> Int32? {
    guard let data = try? Data(contentsOf: RVMPPaths.pidFileURL),
          let text = String(data: data, encoding: .utf8),
          let pid = Int32(text.trimmingCharacters(in: .whitespacesAndNewlines)),
          pid > 0 else {
        return nil
    }
    guard kill(pid, 0) == 0 || errno == EPERM else {
        return nil
    }
    return pid
}

func writePidFile() -> Bool {
    do {
        try FileManager.default.createDirectory(
            at: RVMPPaths.supportDirectory,
            withIntermediateDirectories: true
        )
        let text = "\(getpid())\n"
        try text.write(to: RVMPPaths.pidFileURL, atomically: true, encoding: .utf8)
        return true
    } catch {
        return false
    }
}

func removePidFileIfOwned() {
    guard let data = try? Data(contentsOf: RVMPPaths.pidFileURL),
          let text = String(data: data, encoding: .utf8),
          let pid = Int32(text.trimmingCharacters(in: .whitespacesAndNewlines)),
          pid == getpid() else {
        return
    }
    try? FileManager.default.removeItem(at: RVMPPaths.pidFileURL)
}

func connectToSocket() -> Int32? {
    let fd = socket(AF_UNIX, SOCK_STREAM, 0)
    guard fd >= 0 else { return nil }
    var address = sockaddr_un()
    address.sun_family = sa_family_t(AF_UNIX)
    let pathBytes = Array(RVMPPaths.socketURL.path.utf8)
    let pathCapacity = MemoryLayout.size(ofValue: address.sun_path)
    guard pathBytes.count < pathCapacity else {
        close(fd)
        return nil
    }
    withUnsafeMutableBytes(of: &address.sun_path) { raw in
        raw.copyBytes(from: pathBytes)
        raw[pathBytes.count] = 0
    }
    let addressLength = socklen_t(MemoryLayout<sockaddr_un>.size)
    let result = withUnsafePointer(to: &address) { pointer in
        pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { socketAddress in
            connect(fd, socketAddress, addressLength)
        }
    }
    guard result == 0 else {
        close(fd)
        return nil
    }
    return fd
}

func writeAll(_ data: Data, to fd: Int32) -> Bool {
    data.withUnsafeBytes { raw -> Bool in
        guard let base = raw.baseAddress else { return false }
        var offset = 0
        while offset < raw.count {
            let count = send(fd, base.advanced(by: offset), raw.count - offset, MSG_NOSIGNAL)
            if count > 0 {
                offset += count
            } else if count < 0 && errno == EINTR {
                continue
            } else {
                return false
            }
        }
        return true
    }
}

func sendCommand(_ command: String) -> Bool {
    guard let fd = connectToSocket() else {
        print("rvmp is not running")
        return false
    }
    defer { close(fd) }
    guard writeAll(Data((command + "\n").utf8), to: fd) else {
        print("rvmp is not running")
        return false
    }
    var response = Data()
    var buffer = [UInt8](repeating: 0, count: 1024)
    while true {
        let count = buffer.withUnsafeMutableBytes { raw -> Int in
            guard let base = raw.baseAddress else { return 0 }
            return recv(fd, base, raw.count, 0)
        }
        if count > 0 {
            response.append(contentsOf: buffer[0..<count])
        } else if count < 0 && errno == EINTR {
            continue
        } else {
            break
        }
    }
    let text = String(decoding: response, as: UTF8.self)
        .trimmingCharacters(in: .newlines)
    if !text.isEmpty {
        print(text)
    }
    return true
}

func waitForSocket(timeout: TimeInterval) -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        if let fd = connectToSocket() {
            close(fd)
            return true
        }
        usleep(50_000)
    }
    return false
}

func daemonize() {
    if runningDaemonPid() != nil {
        print("rvmp is already running")
        exit(0)
    }
    _ = CLIConfig.load()
    do {
        try FileManager.default.createDirectory(
            at: RVMPPaths.supportDirectory,
            withIntermediateDirectories: true
        )
        let logURL = RVMPPaths.logFileURL
        try FileManager.default.createDirectory(
            at: logURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        if !FileManager.default.fileExists(atPath: logURL.path) {
            FileManager.default.createFile(atPath: logURL.path, contents: nil)
        }
        let logHandle = try FileHandle(forWritingTo: logURL)
        _ = try logHandle.seekToEnd()
        let process = Process()
        process.executableURL = currentExecutableURL()
        process.arguments = ["start", "--foreground", "--daemon"]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = logHandle
        process.standardError = logHandle
        try process.run()
        if waitForSocket(timeout: 5) {
            print("rvmp started")
            exit(0)
        }
        print("rvmp failed to start")
        exit(1)
    } catch {
        print("rvmp failed to start")
        exit(1)
    }
}

func installSignalHandlers(server: ControlServer, session: Session) -> [DispatchSourceSignal] {
    var sources: [DispatchSourceSignal] = []
    for name in [SIGTERM, SIGINT] {
        _ = signal(name, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: name, queue: .main)
        source.setEventHandler {
            server.stop()
            session.shutdown()
            removePidFileIfOwned()
            exit(0)
        }
        source.resume()
        sources.append(source)
    }
    return sources
}

func runForeground(daemon: Bool) {
    if daemon {
        _ = setsid()
    }
    do {
        try FileManager.default.createDirectory(
            at: RVMPPaths.supportDirectory,
            withIntermediateDirectories: true
        )
    } catch {
        print("rvmp failed to start")
        exit(1)
    }
    let lockFD = RVMPPaths.lockFileURL.path.withCString { open($0, O_CREAT | O_RDWR, 0o644) }
    guard lockFD >= 0 else {
        print("rvmp failed to start")
        exit(1)
    }
    if flock(lockFD, LOCK_EX | LOCK_NB) != 0 {
        close(lockFD)
        print("rvmp is already running")
        exit(0)
    }
    let config = CLIConfig.load()
    let session = Session(config: config)
    let server: ControlServer
    do {
        server = try ControlServer(
            handler: { command in
                session.handle(command)
            },
            onStop: {
                session.shutdown()
                removePidFileIfOwned()
                exit(0)
            }
        )
    } catch {
        print("rvmp failed to start")
        exit(1)
    }
    guard writePidFile() else {
        server.stop()
        print("rvmp failed to start")
        exit(1)
    }
    let signalSources = installSignalHandlers(server: server, session: session)
    session.start()
    server.start()
    _ = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { _ in }
    withExtendedLifetime(lockFD) {
        withExtendedLifetime(signalSources) {
            RunLoop.main.run()
        }
    }
}

func runSnooze(_ rawMinutes: String?) {
    let minutes: String
    if let rawMinutes {
        guard let value = Double(rawMinutes),
              value.isFinite,
              value >= 1,
              value <= 1440 else {
            print("error: snooze expects minutes between 1 and 1440")
            exit(2)
        }
        minutes = rawMinutes
    } else {
        minutes = "10"
    }
    if !sendCommand("snooze \(minutes)") {
        exit(1)
    }
}

func printUsage() {
    print("usage: rvmp start [--foreground] | status | pause | resume | stop | snooze [minutes]")
}

_ = signal(SIGPIPE, SIG_IGN)

let arguments = Array(CommandLine.arguments.dropFirst())
guard let command = arguments.first else {
    printUsage()
    exit(2)
}

switch command {
case "start":
    let flags = Array(arguments.dropFirst())
    switch flags {
    case []:
        daemonize()
    case ["--foreground"]:
        runForeground(daemon: false)
    case ["--foreground", "--daemon"], ["--daemon", "--foreground"]:
        runForeground(daemon: true)
    default:
        printUsage()
        exit(2)
    }
case "status":
    guard arguments.count == 1 else {
        printUsage()
        exit(2)
    }
    _ = CLIConfig.load()
    if !sendCommand("status") {
        exit(1)
    }
case "pause":
    guard arguments.count == 1 else {
        printUsage()
        exit(2)
    }
    if !sendCommand("pause") {
        exit(1)
    }
case "resume":
    guard arguments.count == 1 else {
        printUsage()
        exit(2)
    }
    if !sendCommand("resume") {
        exit(1)
    }
case "stop":
    guard arguments.count == 1 else {
        printUsage()
        exit(2)
    }
    if !sendCommand("stop") {
        exit(1)
    }
case "snooze":
    let rest = Array(arguments.dropFirst())
    guard rest.count <= 1 else {
        printUsage()
        exit(2)
    }
    runSnooze(rest.first)
default:
    printUsage()
    exit(2)
}
