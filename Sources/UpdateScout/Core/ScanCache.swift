import Foundation

enum ScanCache {
    static let directory = URL.cachesDirectory.appending(path: "UpdateScout", directoryHint: .isDirectory)

    static func load<T: Decodable>(_ type: T.Type, from url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    static func save<T: Encodable>(_ value: T, to url: URL) {
        guard !Task.isCancelled, let data = try? JSONEncoder().encode(value) else { return }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try data.write(to: url, options: .atomic)
        } catch {
            // A read-only or full cache directory must not fail a live scan.
        }
    }
}

/// Only display fields survive a restart. Never restore commands or links from disk.
struct ScanSnapshot: Codable, Sendable {
    struct Row: Codable, Sendable {
        let source: SourceKind
        let name, installed, latest: String
        let ignoreKey, groupID, groupTitle: String?

        var item: UpdateItem {
            UpdateItem(source: source, name: name, installedVersion: installed,
                       latestVersion: latest, upgradeCommand: nil, infoURL: nil,
                       ignoreKey: ignoreKey, groupID: groupID, groupTitle: groupTitle)
        }
    }

    static let file = ScanCache.directory.appending(path: "results-v1.json")
    let date: Date
    let rows: [Row]

    init(date: Date, items: [UpdateItem]) {
        self.date = date
        rows = items.map {
            Row(source: $0.source, name: $0.name, installed: $0.installedVersion,
                latest: $0.latestVersion, ignoreKey: $0.ignoreKey,
                groupID: $0.groupID, groupTitle: $0.groupTitle)
        }
    }
}

struct FormulaIndex: Codable, Sendable {
    static let file = ScanCache.directory.appending(path: "formulae-v1.json")
    var date: Date
    let etag: String?
    let versions: [String: String]

    func fresh(at now: Date, force: Bool) -> Bool {
        !force && (0..<3600).contains(now.timeIntervalSince(date))
    }
}

/// When each source last succeeded and last failed, kept across launches.
/// Only the provider's own user-facing message is stored: no commands, paths
/// or links.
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
