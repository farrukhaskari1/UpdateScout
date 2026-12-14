import Foundation

public enum ScoutEngine {
    package static func providers(systemSchedule: SystemUpdateProvider.Schedule, ignored: Set<String>,
        casks: Bool, pins: Set<String>, mas: Bool, force: Bool, patches: Int = 120,
        installers: Int = 720, formula: Int = 60, discover: Bool = true, gitHub: Bool = false,
        catalog: Int = 720) -> [any UpdateProvider] {
        [
            SystemUpdateProvider(schedule: systemSchedule, forceRefresh: force,
                                 patchMinutes: patches, installerMinutes: installers),
            HomebrewProvider(forceRefresh: force, minutes: formula),
            SparkleAppProvider(
                ignoredBundleIDs: ignored,
                deduplicateHomebrewCasks: casks,
                coveredGitHubBundleIDs: pins,
                macAppStoreCoverageEnabled: mas,
                discover: discover, discoverGitHub: gitHub,
                force: force, catalogMinutes: catalog
            ),
            GitHubAppProvider(ignoredBundleIDs: ignored),
            MacAppStoreProvider(),
            MiseProvider(),
            RustupProvider(),
            NpmProvider(),
            PipxProvider(),
            UvToolProvider(),
            PipProvider(),
            GemProvider(),
            CargoProvider(),
            GoBinaryProvider(),
            ComposerProvider(),
            MacPortsProvider(),
            CustomSourceProvider()
        ]
    }
}

extension ScoutEngine {
    public enum ScanError: Error { case unknownSource }

    public struct Update: Codable, Sendable {
        public let source, name, installed, latest: String
    }

    public struct Report: Codable, Sendable {
        public let updates: [Update]
        public let seconds: [String: Double]
        public let failures, skipped: [String]
    }

    public static var sources: [String] { SourceKind.allCases.map(\.rawValue) }

    /// Read-only scan. Opt into custom user commands and system pip explicitly.
    @MainActor public static func scan(sources requested: Set<String> = [], force: Bool = false) async throws -> Report {
        guard requested.isSubset(of: Set(sources)) else { throw ScanError.unknownSource }
        let enabled = requested.isEmpty ? Set(sources).subtracting(["custom", "pip"]) : requested
        let pins = GitHubAppProvider.configuredBundleIDs()
        let candidates = providers(systemSchedule: .init(), ignored: [],
            casks: enabled.contains("homebrewCask"), pins: enabled.contains("githubApp") ? pins : [],
            mas: enabled.contains("macAppStore") && Shell.has("mas"), force: force)
            .filter { enabled.contains($0.kind.rawValue) ||
                ($0.kind == .homebrewFormula && enabled.contains("homebrewCask")) }
        let available = await Shell.offPool { candidates.filter(\.isAvailable) }
        var results = [ProviderReport]()
        await ScanScheduler.run(available) { results.append($0) }
        try Task.checkCancellation()
        let updates = results.flatMap(\.result.items).filter { enabled.contains($0.source.rawValue) }
            .map { Update(source: $0.source.rawValue, name: $0.name,
                          installed: $0.installedVersion, latest: $0.latestVersion) }
            .sorted { ($0.source, $0.name) < ($1.source, $1.name) }
        let active = Set(results.map(\.kind))
        let unavailable = candidates.filter { !active.contains($0.kind) }.map { $0.kind.rawValue }
        let skipped = results.filter { $0.result.issues.contains { $0.severity == .skipped } }.map { $0.kind.rawValue }
        return Report(updates: updates,
            seconds: Dictionary(uniqueKeysWithValues: results.map { ($0.kind.rawValue, $0.seconds) }),
            failures: results.filter(\.failed).map { $0.kind.rawValue }.sorted(),
            skipped: (unavailable + skipped).sorted())
    }
}
