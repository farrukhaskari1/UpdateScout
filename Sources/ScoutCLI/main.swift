import Foundation
import ScoutCore

let usage = """
Usage: updatescout-cli scan [--json] [--force] [--source NAME ...]
       updatescout-cli sources
Default scans exclude pip and custom sources. Selecting custom runs your configured checks.
Exit codes: 0 complete, 1 scan failure, 2 invalid arguments, 3 requested source unavailable.
"""
func stop(_ text: String, code: Int32) -> Never {
    FileHandle.standardError.write(Data((text + "\n").utf8))
    exit(code)
}
var args = CommandLine.arguments.dropFirst()
switch args.popFirst() {
case "sources" where args.isEmpty:
    print(ScoutEngine.sources.joined(separator: "\n"))
case "--help", "-h", nil: print(usage)
case "scan":
    var sources = Set<String>()
    var json = false
    var force = false
    while let arg = args.popFirst() {
        switch arg {
        case "--json": json = true
        case "--force": force = true
        case "--source":
            guard let name = args.popFirst(), ScoutEngine.sources.contains(name) else { stop(usage, code: 2) }
            sources.insert(name)
        default: stop(usage, code: 2)
        }
    }
    do {
        let report = try await ScoutEngine.scan(sources: sources, force: force)
        if json {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            print(String(decoding: try encoder.encode(report), as: UTF8.self))
        } else {
            print("\(report.updates.count) updates from \(report.seconds.count) sources")
            for update in report.updates {
                print("[\(update.source)] \(update.name)  \(update.installed) → \(update.latest)")
            }
            if !report.failures.isEmpty { print("Incomplete: " + report.failures.joined(separator: ", ")) }
            if !report.skipped.isEmpty { print("Unavailable or partly skipped: " + report.skipped.joined(separator: ", ")) }
        }
        if !report.failures.isEmpty { exit(1) }
        if !sources.isEmpty && report.seconds.isEmpty { exit(3) }
    } catch { stop(error.localizedDescription, code: 1) }
default: stop(usage, code: 2)
}
