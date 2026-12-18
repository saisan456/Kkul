import Testing
@testable import KkulKit

@Suite struct AnkiLaunchTests {
    @Test func opensAtStartOnlyWhenWantedAndClosed() {
        #expect(AnkiLaunch.opensAtStart(enabled: true, isInstalled: true, isRunning: false, isTestRun: false))
        #expect(!AnkiLaunch.opensAtStart(enabled: false, isInstalled: true, isRunning: false, isTestRun: false))
        #expect(!AnkiLaunch.opensAtStart(enabled: true, isInstalled: false, isRunning: false, isTestRun: false))
        #expect(!AnkiLaunch.opensAtStart(enabled: true, isInstalled: true, isRunning: true, isTestRun: false))
        #expect(!AnkiLaunch.opensAtStart(enabled: true, isInstalled: true, isRunning: false, isTestRun: true))
    }

    @Test func findsCurrentAndOlderAnki() {
        #expect(AnkiLaunch.bundleIDs == ["net.ankiweb.anki", "net.ankiweb.dtop"])
    }

    actor Counter { var n = 0; func bump() -> Int { n += 1; return n } }

    @Test func waitsUntilReady() async {
        let checks = Counter(), hides = Counter()
        let ready = await AnkiLaunch.waitUntilReady(attempts: 5, interval: .milliseconds(1),
                                                    isReady: { await checks.bump() >= 3 },
                                                    between: { _ = await hides.bump() })
        #expect(ready)
        #expect(await checks.n == 3)
        #expect(await hides.n == 2)
    }

    @Test func givesUpAfterTheLastCheck() async {
        let checks = Counter()
        let ready = await AnkiLaunch.waitUntilReady(attempts: 3, interval: .milliseconds(1),
                                                    isReady: { _ = await checks.bump(); return false })
        #expect(!ready)
        #expect(await checks.n == 3)
    }
}
