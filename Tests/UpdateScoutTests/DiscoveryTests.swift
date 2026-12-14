@testable import ScoutCore
import Foundation
import Testing
@testable import UpdateScout

struct DiscoveryTests {
    let row = #"{"token":"demo","version":"2.0,21","homepage":"https://github.com/org/demo","artifacts":[{"app":["Demo.app"]},{"uninstall":[{"quit":"org.demo"}]}]}"#
    let app = InstalledApp(name: "Demo", bundleID: "org.demo", path: "/Applications/Demo.app",
                           shortVersion: "1.0", buildVersion: "1", feedURL: nil)

    @Test func exactMatchAndFallback() async throws {
        let catalog = try #require(ReleaseDiscovery.parse(Data("[\(row)]".utf8)))
        #expect(catalog.match(app)?.repository == "org/demo")
        let results = await catalog.resolve([app], github: false)
        #expect(results[app.path]?.version == "2.0")
        #expect(results[app.path]?.repository == nil)
        #expect(ReleaseDiscovery.parse(Data("[\(row),\(row)]".utf8)) == nil)
        for (original, replacement) in [("https:", "http:"), ("2.0", "2.0-beta"), ("Demo.app", "Other.app"), ("org.demo", "other.id")] {
            let data = Data("[\(row)]".replacingOccurrences(of: original, with: replacement).utf8)
            #expect(ReleaseDiscovery.parse(data)?.match(app) == nil)
        }
    }

    @Test func historyOmitsCommandsAndDiagnostics() throws {
        let item = UpdateItem(source: .npm, name: "test", installedVersion: "1", latestVersion: "2",
                              upgradeCommand: "private command", infoURL: nil)
        let event = ActivityEntry.update(item, state: .failed("private output"))
        let json = String(decoding: try JSONEncoder().encode(event), as: UTF8.self)
        #expect(!json.contains("private"))
    }

    @Test func cachePolicyCanDisableReuse() {
        let now = Date()
        let index = FormulaIndex(date: now, etag: nil, versions: [:])
        #expect(!index.fresh(at: now, force: false, minutes: 0))
        #expect(index.fresh(at: now.addingTimeInterval(4000), force: false, minutes: 120))
    }
}
