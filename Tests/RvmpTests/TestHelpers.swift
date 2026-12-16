import Foundation

func makeTestDefaults() -> (defaults: UserDefaults, suiteName: String) {
    let suiteName = "com.mcvoid.rvmp.tests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    return (defaults, suiteName)
}
