import Foundation

/// When and how Kkul starts Anki in the background, so Review works without Anki's window.
public enum AnkiLaunch {
    /// Anki's bundle identifiers on macOS: current versions use the first, older ones the second.
    public static let bundleIDs = ["net.ankiweb.anki", "net.ankiweb.dtop"]

    /// How long Kkul waits for AnkiConnect to answer after starting Anki, in checks one second apart.
    public static let waitChecks = 30

    /// After AnkiConnect answers, how many more seconds Kkul keeps Anki hidden while its window settles.
    public static let settleChecks = 4

    /// Kkul opens Anki at start only when the setting is on, Anki is installed but not running,
    /// and this isn't a test, snapshot, or self-test run (those never touch the real Anki).
    public static func opensAtStart(enabled: Bool, isInstalled: Bool, isRunning: Bool, isTestRun: Bool) -> Bool {
        enabled && isInstalled && !isRunning && !isTestRun
    }

    /// Checks `isReady` up to `attempts` times, `interval` apart, and returns true as soon as it is.
    /// `between` runs after each failed check (Kkul hides Anki's window there if it showed one).
    public static func waitUntilReady(attempts: Int = waitChecks, interval: Duration = .seconds(1),
                                      isReady: @Sendable () async -> Bool,
                                      between: @Sendable () async -> Void = {}) async -> Bool {
        for attempt in 0..<max(attempts, 1) {
            if await isReady() { return true }
            await between()
            if attempt < attempts - 1 { try? await Task.sleep(for: interval) }
        }
        return false
    }
}
