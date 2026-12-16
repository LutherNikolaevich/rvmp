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
        if let data = try? Data(contentsOf: url),
           let config = try? JSONDecoder().decode(CLIConfig.self, from: data) {
            return config
        }
        let config = CLIConfig()
        save(config)
        return config
    }

    static func save(_ config: CLIConfig) {
        let url = configURL
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(config)
            try data.write(to: url, options: .atomic)
        } catch {}
    }
}
