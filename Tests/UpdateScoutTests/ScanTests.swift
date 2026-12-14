@testable import ScoutCore
import Foundation
import Testing
@testable import UpdateScout

private struct MockSource: UpdateProvider {
    let kind: SourceKind
    let isAvailable = true
    let work: @Sendable () async -> Void
    func scan() async -> ScanResult {
        await work()
        return ScanResult()
    }
}

private struct MockBrew: CaskInventoryProvider {
    let kind = SourceKind.homebrewFormula
    let isAvailable = true
    let trace: Trace
    func prepareInventory() async -> any UpdateProvider {
        await trace.record("inventory")
        return self
    }
    func scan() async -> ScanResult {
        await trace.record("brew")
        return ScanResult()
    }
}

private actor Trace {
    var events: [String] = []
    var active = 0
    var peak = 0
    func record(_ name: String) async {
        events.append(name)
        active += 1
        peak = max(peak, active)
        try? await Task.sleep(for: .milliseconds(20))
        active -= 1
        events.append(name + " done")
    }
}

struct ScanTests {
    @Test @MainActor func respectsDependenciesAndConcurrency() async throws {
        let trace = Trace()
        var results: [ProviderReport] = []
        await ScanScheduler.run([
            MockSource(kind: .sparkleApp) { await trace.record("sparkle") },
            MockBrew(trace: trace),
            MockSource(kind: .npm) { await trace.record("npm") }
        ], limit: 2) { results.append($0) }
        let events = await trace.events
        let inventory = try #require(events.firstIndex(of: "inventory done"))
        let sparkle = try #require(events.firstIndex(of: "sparkle"))
        let npm = try #require(events.firstIndex(of: "npm"))
        let brew = try #require(events.firstIndex(of: "brew done"))
        #expect(inventory < sparkle)
        #expect(npm < brew)
        #expect(await trace.peak == 2)
        #expect(results.count == 3)
        #expect(results.allSatisfy { $0.seconds > 0 })
    }

    @Test @MainActor func cancellingStopsQueuedWorkAndPublication() async {
        let trace = Trace()
        let (signal, continuation) = AsyncStream<Void>.makeStream()
        let task = Task {
            await ScanScheduler.run([
                MockSource(kind: .npm) {
                    continuation.yield(())
                    try? await Task.sleep(for: .seconds(5))
                },
                MockSource(kind: .sparkleApp) { await trace.record("queued") }
            ], limit: 1) { _ in Issue.record("Published cancelled result") }
        }
        for await _ in signal { break }
        task.cancel()
        await task.value
        #expect(await trace.events.isEmpty)
    }

    @Test func snapshotIsDisplayOnly() throws {
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appending(path: "snapshot")
        let item = UpdateItem(source: .npm, name: "test", installedVersion: "1",
            latestVersion: "2", upgradeCommand: "npm update", infoURL: URL(string: "https://example.org"))
        ScanCache.save(ScanSnapshot(date: .now, items: [item]), to: file)
        let row = try #require(ScanCache.load(ScanSnapshot.self, from: file)?.rows.first)
        #expect(row.item.id == item.id)
        #expect(row.item.upgradeCommand == nil)
        #expect(row.item.infoURL == nil)
        try Data("invalid".utf8).write(to: file)
        #expect(ScanCache.load(ScanSnapshot.self, from: file) == nil)
    }

    @Test func manualRefreshBypassesCache() {
        let now = Date.now
        let index = FormulaIndex(date: now, etag: nil, versions: ["test": "1"])
        #expect(index.fresh(at: now, force: false))
        #expect(!index.fresh(at: now, force: true))
        #expect(!index.fresh(at: now.addingTimeInterval(3600), force: false))
        #expect(!index.fresh(at: now.addingTimeInterval(-1), force: false))
    }

    @Test func searchIsOneEncodedQuery() throws {
        let url = try #require(WebSearch.releaseURL(for: "C++ & Co #1?"))
        let parts = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(parts.host == "duckduckgo.com")
        #expect(parts.queryItems?.count == 1)
        #expect(parts.queryItems?.first?.value?.hasPrefix("C++ & Co #1? ") == true)
        #expect(WebSearch.releaseURL(for: " ") == nil)
    }
}
