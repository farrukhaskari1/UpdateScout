import Foundation
import Testing
@testable import ScoutCore

struct AdvisoryTests {
    private func item(_ source: SourceKind) -> UpdateItem {
        UpdateItem(source: source, name: "example", installedVersion: "1.0", latestVersion: "2.0",
                   upgradeCommand: "private", infoURL: nil, iconPath: "/private")
    }

    @Test func minimalDisclosureAndAssociation() throws {
        #expect(Advisories.Candidate(item(.custom)) == nil)
        #expect(Advisories.Candidate(item(.macOSSystem)) == nil)
        let candidate = try #require(Advisories.Candidate(item(.npm)))
        let query = String(decoding: try JSONEncoder().encode(candidate), as: UTF8.self)
        #expect(!query.contains("private"))
        #expect(!query.contains("2.0"))
        let data = Data(#"{"results":[{"vulns":[{"id":"GHSA-aaaa-bbbb-cccc"}]},{}]}"#.utf8)
        let second = try #require(Advisories.Candidate(item(.pip)))
        let matches = try Advisories.decode(data, for: [candidate, second])
        #expect(matches.count == 1)
        #expect(matches.first?.candidate == candidate)
        #expect(matches.first?.url.host == "osv.dev")
        #expect(throws: (any Error).self) { try Advisories.decode(data, for: [candidate]) }
    }

    @Test func incompleteResultsAreNotClean() throws {
        let candidate = try #require(Advisories.Candidate(item(.cargo)))
        let data = Data(#"{"results":[{"next_page_token":"more"}]}"#.utf8)
        #expect(throws: (any Error).self) { try Advisories.decode(data, for: [candidate]) }
    }
}

extension AdvisoryTests {
    @Test func syntheticLookupWhenRequested() async throws {
        guard ProcessInfo.processInfo.environment["SCOUT_TEST_OSV"] == "1" else { return }
        let demo = try #require(Advisories.Candidate(item(.npm)))
        _ = try await Advisories.query([demo])
    }
}
