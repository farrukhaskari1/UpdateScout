@testable import ScoutCore
import Testing
import Foundation
@testable import UpdateScout

@Test @MainActor func liveBenchmark() async {
    guard ProcessInfo.processInfo.environment["SCOUT_BENCH"] == "1" else { return }
    let store = UpdateStore()
    #if SCOUT_SCHEDULE
    let schedule = SystemUpdateProvider.Schedule()
    #endif
    for i in 1...6 {
        let force = i > 3
        #if SCOUT_SCHEDULE
        let system = SystemUpdateProvider(schedule: schedule, forceRefresh: force)
        #else
        let system = SystemUpdateProvider()
        #endif
        let providers: [any UpdateProvider] = [
            HomebrewProvider(forceRefresh: force), system,
            SparkleAppProvider(ignoredBundleIDs: [], deduplicateHomebrewCasks: true,
                               coveredGitHubBundleIDs: [], macAppStoreCoverageEnabled: false)
        ]
        let start = ContinuousClock.now
        await store.performScan(providers)
        let seconds = start.duration(to: .now)
        print("BENCH", i, seconds, store.items.count, store.issues.filter { $0.severity == .failed }.map { $0.source.rawValue })
        #if SCOUT_TIMINGS
        for report in store.reports {
            print(report.kind.rawValue, report.seconds)
            #if SCOUT_SCHEDULE
            if report.kind == .macOSSystem {
                let reused = report.result.reusedChecks.count
                print("Apple queries reused", reused)
                #expect(reused == ((2...3).contains(i) ? 2 : 0))
            }
            #endif
        }
        #expect(store.reports.count == 3)
        let failures = store.reports.filter { $0.failed }
        #expect(failures.isEmpty)
        #endif
    }
}
