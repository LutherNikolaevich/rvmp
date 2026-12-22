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

func requestCommand(_ command: String) -> String? {
    guard let fd = connectToSocket() else { return nil }
    defer { close(fd) }
    guard writeAll(Data((command + "\n").utf8), to: fd) else { return nil }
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
    return String(decoding: response, as: UTF8.self)
        .trimmingCharacters(in: .newlines)
}

func sendCommand(_ command: String) -> Bool {
    guard let text = requestCommand(command) else {
        print("rvmp is not running")
        return false
    }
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

func waitForProcessExit(_ pid: Int32, timeout: TimeInterval) -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        if kill(pid, 0) != 0 && errno == ESRCH {
            return true
        }
        usleep(50_000)
    }
    return kill(pid, 0) != 0 && errno == ESRCH
}

func restart() {
    guard let pid = runningDaemonPid() else {
        daemonize()
        return
    }
    guard requestCommand("stop") != nil, waitForProcessExit(pid, timeout: 5) else {
        print("rvmp failed to stop")
        exit(1)
    }
    daemonize(successMessage: "rvmp restarted")
}

func daemonize(successMessage: String = "rvmp started") {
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
            print(successMessage)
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

func startOrReport() {
    if runningDaemonPid() != nil {
        _ = CLIConfig.load()
        if !sendCommand("status") {
            exit(1)
        }
        return
    }
    daemonize()
}

func helpRow(_ left: String, _ right: String, width: Int = 24) -> String {
    guard !right.isEmpty else { return left }
    let padding = max(1, width - left.count)
    return left + String(repeating: " ", count: padding) + right
}

func printHelp() {
    let lines = [
        "rvmp — terminal habit timers",
        "",
        "usage:",
        helpRow("  rvmp", "start the daemon, or print status if running"),
        helpRow("  rvmp <command> [args]", "see commands below"),
        helpRow("  rvmp -h, --help", "show this help"),
        "",
        "commands:",
        helpRow("  start, -s", "start the background daemon"),
        helpRow("  status, -i", "print the countdown line for each enabled timer"),
        helpRow("  pause, -p", "freeze all running timers"),
        helpRow("  resume, -u", "resume paused timers"),
        helpRow("  snooze, -z [minutes]", "push enabled timers back (1-1440, default 10)"),
        helpRow("  restart, -r", "stop and relaunch the daemon, starting it if needed"),
        helpRow("  stop, -x", "stop the daemon and remove its pid file and socket"),
        helpRow("  enable", "start rvmp automatically at login"),
        helpRow("  disable", "stop auto-launch at login and remove its agent"),
        "",
        "options:",
        helpRow("  -h, --help", "show this help"),
        helpRow("  start --foreground", "run in the foreground and draw the countdown in place"),
        helpRow("", "instead of detaching; end it with \"rvmp stop\""),
        "",
        "examples:",
        helpRow("  rvmp", "start the daemon, or show status if already running"),
        helpRow("  rvmp snooze 20", "push every timer back 20 minutes"),
        helpRow("  rvmp -p", "pause all timers (rvmp -u resumes them)"),
        helpRow("  rvmp -r", "reload the config and restart the daemon"),
        helpRow("  rvmp enable", "start rvmp automatically when you log in"),
        "",
        helpRow("config", "~/.config/rvmp/config.json (created on first run)", width: 8),
        helpRow("log", "~/Library/Logs/rvmp.log (daemon output)", width: 8),
        helpRow("agent", "~/Library/LaunchAgents/com.mcvoid.rvmp.plist", width: 8),
        "",
        "Timers pause while the screen is locked or asleep and resume on wake.",
    ]
    print(lines.joined(separator: "\n"))
}

func printUsage() {
    FileHandle.standardError.write(
        Data("usage: rvmp [command] [args]\nrun 'rvmp -h' for help\n".utf8)
    )
}

_ = signal(SIGPIPE, SIG_IGN)

let flagAliases = [
    "-s": "start",
    "-i": "status",
    "-p": "pause",
    "-u": "resume",
    "-x": "stop",
    "-r": "restart",
    "-z": "snooze",
]

var arguments = Array(CommandLine.arguments.dropFirst())
guard let first = arguments.first else {
    startOrReport()
    exit(0)
}
if let mapped = flagAliases[first] {
    arguments[0] = mapped
}
let command = arguments[0]

switch command {
case "-h", "--help", "help":
    printHelp()
    exit(0)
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
case "restart":
    guard arguments.count == 1 else {
        printUsage()
        exit(2)
    }
    restart()
case "enable":
    guard arguments.count == 1 else {
        printUsage()
        exit(2)
    }
    enableLaunchAtLogin()
case "disable":
    guard arguments.count == 1 else {
        printUsage()
        exit(2)
    }
    disableLaunchAtLogin()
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
