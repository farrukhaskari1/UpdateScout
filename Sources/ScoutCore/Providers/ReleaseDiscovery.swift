import Foundation

/// Download the public catalog once. Match locally, never sending inventory to a search engine.
package struct ReleaseDiscovery: Codable, Sendable {
    package struct Match: Codable, Sendable {
        package let version: String
        package let homepage: URL
        let file: String
        let repository: String?

        package var confidence: String {
            repository == nil ? "Catalog · bundle and filename match" : "GitHub release · catalog match"
        }
    }

    let fetched: Date
    let index: [String: Match]
    static let file = ScanCache.directory.appending(path: "discovery-v1.json")

    static func parse(_ data: Data) -> ReleaseDiscovery? {
        guard let rows = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return nil }
        var matches = [String: Match]()
        var ambiguous = Set<String>()
        for row in rows {
            guard row["disabled"] as? Bool != true, row["deprecated"] as? Bool != true,
                  let token = row["token"] as? String, !token.contains("@"),
                  let raw = row["version"] as? String,
                  let version = raw.split(separator: ",").first.map(String.init),
                  stable(version), let page = row["homepage"] as? String,
                  let url = URL(string: page), url.scheme == "https", url.host != nil,
                  url.user == nil, url.password == nil,
                  let artifacts = row["artifacts"] as? [[String: Any]] else { continue }
            let files = artifacts.compactMap { ($0["app"] as? [Any])?.first as? String }
            let ids = artifacts.flatMap { $0["uninstall"] as? [[String: Any]] ?? [] }
                .compactMap { $0["quit"] as? String }
            guard files.count == 1, ids.count == 1, let id = ids.first, id.contains(".") else { continue }
            let parts = url.pathComponents.dropFirst()
            let repo = url.host == "github.com" && parts.count == 2 &&
                parts.allSatisfy { $0.wholeMatch(of: /[A-Za-z0-9_.-]+/) != nil }
                ? parts.joined(separator: "/") : nil
            if matches[id] != nil { ambiguous.insert(id) }
            matches[id] = Match(version: version, homepage: url, file: files[0], repository: repo)
        }
        for id in ambiguous { matches[id] = nil }
        return matches.isEmpty ? nil : ReleaseDiscovery(fetched: .now, index: matches)
    }

    static func stable(_ value: String) -> Bool {
        value.wholeMatch(of: /[0-9]+(\.[0-9]+){1,4}/) != nil
    }

    func match(_ app: InstalledApp) -> Match? {
        guard let candidate = index[app.bundleID], Self.stable(app.shortVersion),
              URL(fileURLWithPath: app.path).lastPathComponent == candidate.file else { return nil }
        return candidate
    }

    static func catalog(force: Bool, minutes: Int) async -> ReleaseDiscovery? {
        if !force, let cache = ScanCache.load(Self.self, from: file),
           (0..<Double(max(0, minutes)) * 60).contains(Date.now.timeIntervalSince(cache.fetched)) {
            return cache
        }
        guard let url = URL(string: "https://formulae.brew.sh/api/cask.json"),
              let data = await Registries.data(from: url), !Task.isCancelled,
              let catalog = parse(data) else { return nil }
        ScanCache.save(catalog, to: file)
        return catalog
    }

    func resolve(_ apps: [InstalledApp], github: Bool) async -> [String: Match] {
        let rows = await Registries.mapConcurrently(apps, limit: 3) { app -> (String, Match)? in
            guard let candidate = match(app) else { return nil }
            if github, let repo = candidate.repository,
               let release = await Registries.githubLatestRelease(repo) {
                let tag = release.tag.hasPrefix("v") ? String(release.tag.dropFirst()) : release.tag
                if Self.stable(tag), Version.compare(tag, candidate.version) != .orderedAscending {
                    return (app.path, Match(version: tag, homepage: candidate.homepage.appending(path: "releases/latest"),
                                            file: candidate.file, repository: repo))
                }
            }
            return (app.path, Match(version: candidate.version, homepage: candidate.homepage,
                                    file: candidate.file, repository: nil))
        }
        return Dictionary(rows, uniquingKeysWith: { first, _ in first })
    }
}
