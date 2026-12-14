import Testing
import Foundation
@testable import UpdateScout

@Test @MainActor func liveBenchmark() async {
    guard ProcessInfo.processInfo.environment["SCOUT_BENCH"] == "1" else { return }
    let store = UpdateStore()
    let providers: [any UpdateProvider] = [
        HomebrewProvider(), SystemUpdateProvider(),
        SparkleAppProvider(ignoredBundleIDs: [], deduplicateHomebrewCasks: true,
                           coveredGitHubBundleIDs: [], macAppStoreCoverageEnabled: false)]
    for i in 1...3 {
        let start = ContinuousClock.now
        await store.performScan(providers)
        #if SCOUT_TIMINGS
        for report in store.reports {
            print(report.kind.rawValue, report.seconds)
        }
        print("Catalog cached", FileManager.default.fileExists(atPath: FormulaIndex.file.path))
        #endif
        print("BENCH", i, start.duration(to: .now), store.items.count, store.issues.filter{$0.severity == .failed}.map{$0.source.rawValue})
    }
}
