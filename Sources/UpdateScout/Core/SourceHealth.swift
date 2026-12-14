import Foundation
import ScoutCore

/// When each source last succeeded and last failed, kept across launches.
/// Store only a summary. A live provider error can contain arbitrary tool output.
struct SourceHealth: Codable, Sendable, Equatable {
    struct Entry: Codable, Sendable, Equatable {
        var lastSuccess: Date?
        var lastFailure: Date?
        var failureMessage: String?
    }

    static let file = ScanCache.directory.appending(path: "source-health-v1.json")
    static let messageLimit = 300
    var entries: [SourceKind: Entry] = [:]

    mutating func record(_ kind: SourceKind, failures: [String], at date: Date) {
        var entry = entries[kind] ?? Entry()
        if failures.isEmpty {
            entry.lastSuccess = date
        } else {
            entry.lastFailure = date
            entry.failureMessage = String(failures.joined(separator: " ").prefix(Self.messageLimit))
        }
        entries[kind] = entry
    }
}
