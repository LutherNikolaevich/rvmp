import AppKit
import ApplicationServices
import Observation

@MainActor
@Observable
final class AccessibilityPermissions {
    static let settingsURL = URL(
        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
    )!

    private(set) var isTrusted: Bool
    private let trustCheck: () -> Bool

    init(trustCheck: @escaping () -> Bool = { AXIsProcessTrusted() }) {
        self.trustCheck = trustCheck
        self.isTrusted = trustCheck()
    }

    func refresh() {
        let trusted = trustCheck()
        if trusted != isTrusted {
            isTrusted = trusted
        }
    }

    func requestAccess() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        let prompted = AXIsProcessTrustedWithOptions(options)
        let trusted = trustCheck() || prompted
        if trusted != isTrusted {
            isTrusted = trusted
        }
        if !trusted {
            openSettings()
        }
    }

    func openSettings() {
        NSWorkspace.shared.open(Self.settingsURL)
    }
}
