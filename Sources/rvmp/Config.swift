import Darwin
import Foundation
import RvmpCore

struct CLIConfig: Codable, Equatable, Sendable {
    var eyeEnabled = true
    var eyeInterval: TimeInterval = 1200
    var waterEnabled = true
    var waterInterval: TimeInterval = 2700
    var pomodoroEnabled = true
    var focusLength: TimeInterval = 1500
    var shortBreakLength: TimeInterval = 300
    var longBreakLength: TimeInterval = 900
    var longBreakEvery = 4
    var autoStartNextPhase = false
    var notificationSound = true

    static var configURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config")
            .appendingPathComponent("rvmp")
            .appendingPathComponent("config.json")
    }

    var engineConfig: EngineConfig {
        EngineConfig(
            eyeInterval: eyeInterval,
            waterInterval: waterInterval,
            focusLength: focusLength,
            shortBreakLength: shortBreakLength,
            longBreakLength: longBreakLength,
            longBreakEvery: longBreakEvery,
            autoStartNextPhase: autoStartNextPhase
        )
    }

    static func load() -> CLIConfig {
        let url = configURL
        let path = url.path
        if !FileManager.default.fileExists(atPath: path) {
            let config = CLIConfig()
            do {
                try save(config)
            } catch {
                print("error: \(path): \(error.localizedDescription)")
                exit(1)
            }
            return config
        }
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            print("error: \(path): \(error.localizedDescription)")
            exit(1)
        }
        let config: CLIConfig
        do {
            config = try JSONDecoder().decode(CLIConfig.self, from: data)
        } catch {
            print("error: \(path): \(error.localizedDescription)")
            exit(1)
        }
        do {
            try validate(config)
        } catch {
            print("error: \(path): \(error.localizedDescription)")
            exit(1)
        }
        return config
    }

    static func save(_ config: CLIConfig) throws {
        let url = configURL
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(config)
        try data.write(to: url, options: .atomic)
    }

    private static func validate(_ config: CLIConfig) throws {
        try validateInterval(config.eyeInterval, name: "eyeInterval")
        try validateInterval(config.waterInterval, name: "waterInterval")
        try validateInterval(config.focusLength, name: "focusLength")
        try validateInterval(config.shortBreakLength, name: "shortBreakLength")
        try validateInterval(config.longBreakLength, name: "longBreakLength")
        guard config.longBreakEvery >= 1 else {
            throw CLIConfigError.invalidValue("longBreakEvery must be at least 1")
        }
    }

    private static func validateInterval(_ value: Double, name: String) throws {
        guard value.isFinite && value > 0 else {
            throw CLIConfigError.invalidValue("\(name) must be a finite number greater than 0")
        }
    }
}

enum CLIConfigError: LocalizedError {
    case invalidValue(String)

    var errorDescription: String? {
        switch self {
        case .invalidValue(let message):
            return message
        }
    }
}
