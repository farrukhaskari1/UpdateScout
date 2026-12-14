import Foundation
import Testing
@testable import ScoutCore
@testable import UpdateScout

struct SourceHealthTests {
    @Test
    func keepsLastSuccessThroughALaterFailure() throws {
        var health = SourceHealth()
        let first = Date(timeIntervalSince1970: 1_000)
        let second = Date(timeIntervalSince1970: 2_000)
        health.record(.npm, failures: [], at: first)
        health.record(.npm, failures: ["npm timed out."], at: second)

        let entry = try #require(health.entries[.npm])
        #expect(entry.lastSuccess == first)
        #expect(entry.lastFailure == second)
        #expect(entry.failureMessage == "npm timed out.")
    }

    @Test
    func truncatesLongMessagesAndRoundTrips() throws {
        var health = SourceHealth()
        health.record(.pip, failures: [String(repeating: "x", count: 1_000)], at: Date(timeIntervalSince1970: 3_000))
        #expect(health.entries[.pip]?.failureMessage?.count == SourceHealth.messageLimit)

        let decoded = try JSONDecoder().decode(SourceHealth.self, from: JSONEncoder().encode(health))
        #expect(decoded == health)
    }
}

struct PrivacyInventoryTests {
    @Test
    func everyCommandBasedSourceListsWhatItRuns() {
        let networkOnly: Set<SourceKind> = [.githubApp, .custom]
        for kind in SourceKind.allCases where !networkOnly.contains(kind) {
            #expect(!PrivacyInventory.contacts(for: kind).commands.isEmpty, "\(kind) lists no commands")
        }
    }

    @Test
    func customSourceHostsFollowItsLatestSource() throws {
        let json = #"""
        [{"id": "deno", "title": "Deno", "requires": "deno",
          "command": ["deno", "--version"], "currentPattern": "deno (?<current>\\S+)",
          "latestFrom": {"github": "denoland/deno"}}]
        """#
        let source = try #require(try JSONDecoder().decode([CustomSource].self, from: Data(json.utf8)).first)
        let contacts = PrivacyInventory.contacts(for: source)
        #expect(contacts.commands == ["deno --version"])
        #expect(contacts.hosts == ["api.github.com"])
    }
}
