@testable import ScoutCore
import Foundation
import Testing
@testable import UpdateScout

struct SystemScheduleTests {
    typealias Provider = SystemUpdateProvider
    private let epoch = Date(timeIntervalSince1970: 1_700_000_000)

    private func provider(_ schedule: Provider.Schedule, _ offset: TimeInterval = 0,
                          force: Bool = false) -> Provider {
        let date = epoch.addingTimeInterval(offset)
        return Provider(schedule: schedule, forceRefresh: force, now: { date }) { check in
            let text = check == .patches
                ? "No new software available."
                : "* Title: macOS Test, Version: 99.0, Size: 1KiB"
            return CommandResult(stdout: text, stderr: "", exitCode: 0)
        }
    }

    @Test func expiresIndependentlyAndRefreshesOnDemand() async {
        let schedule = Provider.Schedule()
        let initial = await provider(schedule).scan()
        #expect(initial.items.count == 1)
        #expect(initial.reusedChecks.isEmpty)
        let warm = await provider(schedule, 7199).scan()
        #expect(warm.reusedChecks.count == 2)
        #expect(warm.items == initial.items)
        let patches = await provider(schedule, 7200).scan()
        #expect(patches.reusedChecks == [.installers: epoch])
        let both = await provider(schedule, 43200).scan()
        #expect(both.reusedChecks.isEmpty)
        let manual = await provider(schedule, 43201, force: true).scan()
        #expect(manual.reusedChecks.isEmpty)
        let rollback = await provider(schedule).scan()
        #expect(rollback.reusedChecks.isEmpty)
    }

    @Test func retriesFailedChecksWithoutLosingSuccessfulPeer() async {
        let schedule = Provider.Schedule()
        _ = await provider(schedule).scan()
        var manual = provider(schedule, 10, force: true)
        let success = manual.run
        manual.run = { check in
            if check == .patches { return nil }
            return await success(check)
        }
        let partial = await manual.scan()
        #expect(partial.issues.count == 1)
        #expect(partial.items.count == 1)
        let retry = await provider(schedule, 20).scan()
        #expect(retry.reusedChecks == [.installers: epoch.addingTimeInterval(10)])
    }

    @Test func malformedOutputNeverCountsAsFresh() async {
        let schedule = Provider.Schedule()
        var invalid = provider(schedule)
        invalid.run = { _ in CommandResult(stdout: "unexpected", stderr: "", exitCode: 0) }
        let result = await invalid.scan()
        #expect(result.issues.count == 2)
        let retry = await provider(schedule, 1).scan()
        #expect(retry.reusedChecks.isEmpty)
    }

    @Test func cancellationDoesNotPopulateSchedule() async {
        let schedule = Provider.Schedule()
        var slow = provider(schedule)
        let (signal, continuation) = AsyncStream<Void>.makeStream()
        let success = slow.run
        slow.run = { check in
            continuation.yield(())
            try? await Task.sleep(for: .seconds(10))
            return await success(check)
        }
        let task = Task { [slow] in await slow.scan() }
        for await _ in signal { break }
        task.cancel()
        _ = await task.value
        let retry = await provider(schedule, 1).scan()
        #expect(retry.reusedChecks.isEmpty)
    }
}
