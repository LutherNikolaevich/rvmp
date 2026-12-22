import Foundation

public enum LaunchAgentPlist {
    public static let label = "com.mcvoid.rvmp"

    public static func propertyList(
        executablePath: String,
        logPath: String
    ) -> [String: Any] {
        [
            "Label": label,
            "ProgramArguments": [
                executablePath,
                "start",
                "--foreground",
                "--daemon"
            ],
            "RunAtLoad": true,
            "KeepAlive": false,
            "StandardOutPath": logPath,
            "StandardErrorPath": logPath
        ]
    }

    public static func data(
        executablePath: String,
        logPath: String
    ) throws -> Data {
        try PropertyListSerialization.data(
            fromPropertyList: propertyList(
                executablePath: executablePath,
                logPath: logPath
            ),
            format: .xml,
            options: 0
        )
    }
}
