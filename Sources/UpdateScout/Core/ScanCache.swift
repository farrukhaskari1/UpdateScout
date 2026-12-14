import Foundation

enum ScanCache {
    static let directory = URL.cachesDirectory.appending(path: "UpdateScout", directoryHint: .isDirectory)

    static func load<T: Decodable>(_ type: T.Type, from url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    static func save<T: Encodable>(_ value: T, to url: URL, evenIfCancelled: Bool = false) {
        guard !Task.isCancelled || evenIfCancelled, let data = try? JSONEncoder().encode(value) else { return }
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

    func fresh(at now: Date, force: Bool, minutes: Int = 60) -> Bool {
        !force && (0..<Double(max(0, minutes)) * 60).contains(now.timeIntervalSince(date))
    }
}
