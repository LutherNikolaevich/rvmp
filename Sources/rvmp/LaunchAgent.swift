import Darwin
import Foundation
import RvmpCore

extension RVMPPaths {
    static var launchAgentsDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library")
            .appendingPathComponent("LaunchAgents", isDirectory: true)
    }

    static var launchAgentPlistURL: URL {
        launchAgentsDirectory
            .appendingPathComponent("\(LaunchAgentPlist.label).plist")
    }
}

private struct LaunchctlResult {
    let status: Int32
    let output: String
}

enum LaunchAgentError: LocalizedError {
    case plistGeneration(String)
    case fileOperation(action: String, path: String, reason: String)
    case launchctlUnavailable(String)
    case launchctlFailed(operation: String, status: Int32, output: String)

    var errorDescription: String? {
        switch self {
        case .plistGeneration(let reason):
            return "could not generate launch agent: \(reason)"
        case .fileOperation(let action, let path, let reason):
            return "could not \(action) \(path): \(reason)"
        case .launchctlUnavailable(let reason):
            return "could not run launchctl: \(reason)"
        case .launchctlFailed(let operation, let status, let output):
            let detail = output
                .split(whereSeparator: { $0.isNewline })
                .map(String.init)
                .filter { !$0.isEmpty }
                .joined(separator: " ")
            if detail.isEmpty {
                return "launchctl \(operation) failed with exit status \(status)"
            }
            return "launchctl \(operation) failed with exit status \(status): \(detail)"
        }
    }
}

private let launchctlPath = "/bin/launchctl"

private func launchctlDomain() -> String {
    "gui/\(getuid())"
}

private func launchctlServiceTarget() -> String {
    "\(launchctlDomain())/\(LaunchAgentPlist.label)"
}

private func runLaunchctl(_ arguments: [String]) throws -> LaunchctlResult {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: launchctlPath)
    process.arguments = arguments
    process.standardInput = FileHandle.nullDevice
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = pipe
    do {
        try process.run()
    } catch {
        throw LaunchAgentError.launchctlUnavailable(error.localizedDescription)
    }
    try? pipe.fileHandleForWriting.close()
    let output = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return LaunchctlResult(
        status: process.terminationStatus,
        output: String(decoding: output, as: UTF8.self)
    )
}

private func isLaunchAgentLoaded() throws -> Bool {
    let target = launchctlServiceTarget()
    let result = try runLaunchctl(["print", target])
    if result.status == 0 {
        return true
    }
    if result.status == 113
        || result.output.localizedCaseInsensitiveContains("Could not find service") {
        return false
    }
    throw LaunchAgentError.launchctlFailed(
        operation: "print \(target)",
        status: result.status,
        output: result.output
    )
}

private func runLaunchctlChecked(_ arguments: [String], operation: String) throws {
    let result = try runLaunchctl(arguments)
    guard result.status == 0 else {
        throw LaunchAgentError.launchctlFailed(
            operation: operation,
            status: result.status,
            output: result.output
        )
    }
}

private func createDirectory(at url: URL) throws {
    do {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    } catch {
        throw LaunchAgentError.fileOperation(
            action: "create directory",
            path: url.path,
            reason: error.localizedDescription
        )
    }
}

private func writeLaunchAgentPlist(_ data: Data, to url: URL) throws {
    do {
        try data.write(to: url, options: .atomic)
    } catch {
        throw LaunchAgentError.fileOperation(
            action: "write",
            path: url.path,
            reason: error.localizedDescription
        )
    }
}

private func removeLaunchAgentPlist(at url: URL) throws {
    do {
        try FileManager.default.removeItem(at: url)
    } catch let error as CocoaError where error.code == .fileNoSuchFile {
        return
    } catch {
        throw LaunchAgentError.fileOperation(
            action: "remove",
            path: url.path,
            reason: error.localizedDescription
        )
    }
}

private func performEnableLaunchAtLogin() throws -> String {
    let plistURL = RVMPPaths.launchAgentPlistURL
    let logURL = RVMPPaths.logFileURL
    let executablePath = currentExecutableURL().standardizedFileURL.path
    let desiredData: Data
    do {
        desiredData = try LaunchAgentPlist.data(
            executablePath: executablePath,
            logPath: logURL.path
        )
    } catch {
        throw LaunchAgentError.plistGeneration(error.localizedDescription)
    }

    let loaded = try isLaunchAgentLoaded()
    let existingData = try? Data(contentsOf: plistURL)
    if loaded && existingData == desiredData {
        return "rvmp auto-launch is already enabled"
    }

    try createDirectory(at: plistURL.deletingLastPathComponent())
    try createDirectory(at: logURL.deletingLastPathComponent())
    try writeLaunchAgentPlist(desiredData, to: plistURL)

    let serviceTarget = launchctlServiceTarget()
    if loaded {
        try runLaunchctlChecked(
            ["bootout", serviceTarget],
            operation: "bootout \(serviceTarget)"
        )
    }
    let domain = launchctlDomain()
    try runLaunchctlChecked(
        ["bootstrap", domain, plistURL.path],
        operation: "bootstrap \(domain)"
    )
    return loaded ? "rvmp auto-launch updated" : "rvmp auto-launch enabled"
}

private func performDisableLaunchAtLogin() throws -> String {
    let plistURL = RVMPPaths.launchAgentPlistURL
    let loaded = try isLaunchAgentLoaded()
    let hasPlist = FileManager.default.fileExists(atPath: plistURL.path)
    if !loaded && !hasPlist {
        return "rvmp auto-launch is already disabled"
    }

    if loaded {
        let serviceTarget = launchctlServiceTarget()
        try runLaunchctlChecked(
            ["bootout", serviceTarget],
            operation: "bootout \(serviceTarget)"
        )
    }
    try removeLaunchAgentPlist(at: plistURL)
    return "rvmp auto-launch disabled"
}

func enableLaunchAtLogin() {
    do {
        print(try performEnableLaunchAtLogin())
    } catch {
        print("error: \(error.localizedDescription)")
        exit(1)
    }
}

func disableLaunchAtLogin() {
    do {
        print(try performDisableLaunchAtLogin())
    } catch {
        print("error: \(error.localizedDescription)")
        exit(1)
    }
}
