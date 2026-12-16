import Foundation

struct Notifier: Sendable {
    let sound: Bool

    init(sound: Bool) {
        self.sound = sound
    }

    func notify(title: String, body: String) {
        if sound {
            FileHandle.standardOutput.write(Data("\u{7}".utf8))
        }
        let script = "display notification \"\(Self.escape(body))\" with title \"\(Self.escape(title))\""
        Task.detached {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            process.arguments = ["-e", script]
            do {
                try process.run()
                process.waitUntilExit()
            } catch {}
        }
    }

    private static func escape(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }
}
