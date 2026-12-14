import Foundation

/// Mac App Store apps, via the `mas` CLI.
struct MacAppStoreProvider: UpdateProvider {
    let kind: SourceKind = .macAppStore
    var isAvailable: Bool { Shell.has("mas") }

    func scan() async -> ScanResult {
        guard isAvailable else { return ScanResult() }
        guard let result = await Shell.runAsync("mas", ["outdated"], timeout: 120) else {
            return issue("Could not run `mas outdated`.")
        }
        guard result.ok else {
            let detail = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            return issue(detail.isEmpty ? "`mas outdated` failed." : detail)
        }

        // Warm the bundle inventory off the cooperative pool; `matchPath` below
        // needs it and the first call walks every .app on disk.
        _ = await Shell.offPool { AppInventory.scan() }

        let items = Self.parse(result.stdout, iconPath: AppInventory.matchPath(for:))
        return ScanResult(items: items, issues: [])
    }

    static func parse(_ output: String, iconPath: (String) -> String? = { _ in nil }) -> [UpdateItem] {
        var items: [UpdateItem] = []
        // Lines look like: "497799835  Xcode (15.0 -> 15.1)"
        let pattern = #"^\s*(\d+)\s+(.+?)\s+\(([^)]*?)\s*(?:->|→)\s*([^)]*?)\)\s*$"#
        let regex = try? NSRegularExpression(pattern: pattern, options: [.anchorsMatchLines])

        for line in output.split(separator: "\n") {
            let text = String(line)
            let range = NSRange(text.startIndex..., in: text)
            guard let match = regex?.firstMatch(in: text, range: range), match.numberOfRanges == 5,
                  let idRange = Range(match.range(at: 1), in: text),
                  let nameRange = Range(match.range(at: 2), in: text),
                  let oldRange = Range(match.range(at: 3), in: text),
                  let newRange = Range(match.range(at: 4), in: text)
            else { continue }

            let appID = String(text[idRange])
            let name = String(text[nameRange]).trimmingCharacters(in: .whitespaces)
            items.append(UpdateItem(
                source: .macAppStore,
                name: name,
                installedVersion: String(text[oldRange]).trimmingCharacters(in: .whitespaces),
                latestVersion: String(text[newRange]).trimmingCharacters(in: .whitespaces),
                upgradeCommand: "mas upgrade \(appID)",
                infoURL: URL(string: "macappstore://apps.apple.com/app/id\(appID)"),
                iconPath: iconPath(name)
            ))
        }
        return items
    }
}

/// macOS system and Apple-supplied software updates.
package struct SystemUpdateProvider: UpdateProvider {
    package let kind: SourceKind = .macOSSystem
    package var isAvailable: Bool { FileManager.default.isExecutableFile(atPath: "/usr/sbin/softwareupdate") }

    package enum Check: String, Sendable {
        case patches = "--list"
        case installers = "--list-full-installers"


    }

    // Keep executable results in memory only. Each store owns one schedule.
    package actor Schedule {
        package init() {}
        struct Entry: Sendable {
            let date: Date
            let items: [UpdateItem]
        }

        private var entries: [Check: Entry] = [:]

        func lookup(_ check: Check, at now: Date, force: Bool, minutes: Int) -> Entry? {
            guard !force, let entry = entries[check],
                  (0..<Double(max(0, minutes)) * 60).contains(now.timeIntervalSince(entry.date))
            else { return nil }
            return entry
        }

        func record(_ check: Check, items: [UpdateItem]?, at now: Date) {
            guard !Task.isCancelled else { return }
            entries[check] = items.map { Entry(date: now, items: $0) }
        }
    }

    var schedule = Schedule()
    var forceRefresh = false
    var patchMinutes = 120
    var installerMinutes = 720
    var now: @Sendable () -> Date = { .now }
    var run: @Sendable (Check) async -> CommandResult? = { check in
        await Shell.runRawAsync(executable: "/usr/sbin/softwareupdate",
                                arguments: [check.rawValue],
                                timeout: check == .patches ? 300 : 180)
    }

    package func scan() async -> ScanResult {
        guard isAvailable, !Task.isCancelled else { return ScanResult() }
        let os = ProcessInfo.processInfo.operatingSystemVersion
        let installed = "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)"
        async let patches = check(.patches, installed: installed)
        async let installers = check(.installers, installed: installed)
        return await installers + patches
    }

    private func check(_ check: Check, installed: String) async -> ScanResult {
        if let entry = await schedule.lookup(check, at: now(), force: forceRefresh,
                                              minutes: check == .patches ? patchMinutes : installerMinutes) {
            return ScanResult(items: entry.items, reusedChecks: [check: entry.date])
        }
        guard !Task.isCancelled else { return ScanResult() }
        let result = await run(check)
        guard !Task.isCancelled else { return ScanResult() }
        let output = result.map { $0.stdout + "\n" + $0.stderr } ?? ""
        let items: [UpdateItem]?
        if result?.ok != true {
            items = nil
        } else if check == .patches {
            let parsed = Self.parseListOutput(output, installedOS: installed)
            items = parsed.isEmpty && !output.contains("No new software available") ? nil : parsed
        } else if let best = Self.bestFullInstaller(in: output) {
            items = Self.majorUpgrade(best, installedOS: installed).map { [$0] } ?? []
        } else {
            items = nil
        }
        await schedule.record(check, items: items, at: now())
        guard let items else {
            let detail = result.flatMap { $0.ok ? nil : Shell.conciseError(from: $0) }
            return issue("Could not verify `softwareupdate \(check.rawValue)`. " +
                         (detail ?? "Try Check Now again."))
        }
        return ScanResult(items: items)
    }

    static func parseListOutput(_ output: String, installedOS: String) -> [UpdateItem] {
        let lines = output.split(separator: "\n").map(String.init)
        var items: [UpdateItem] = []
        var pendingLabel: String?

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("* Label:") {
                pendingLabel = trimmed.replacingOccurrences(of: "* Label:", with: "").trimmingCharacters(in: .whitespaces)
                continue
            }
            guard let label = pendingLabel, trimmed.hasPrefix("Title:") else { continue }

            // Fields are comma-separated `Key: Value` pairs, but a title can
            // itself contain a comma — so read the version by key and keep the
            // label as the display name, which is always unambiguous.
            var version = "—"
            for field in trimmed.split(separator: ",") {
                let pair = field.split(separator: ":", maxSplits: 1).map {
                    $0.trimmingCharacters(in: .whitespaces)
                }
                guard pair.count == 2, pair[0] == "Version" else { continue }
                version = pair[1]
                break
            }

            let isOSUpdate = label.lowercased().contains("macos")
            items.append(UpdateItem(
                source: .macOSSystem,
                name: label,
                installedVersion: isOSUpdate ? installedOS : "—",
                latestVersion: version,
                upgradeCommand: "sudo softwareupdate --install \(Shell.quoteArgument(label))",
                infoURL: URL(string: "x-apple.systempreferences:com.apple.preferences.softwareupdate")
            ))
            pendingLabel = nil
        }

        return items
    }

    /// `softwareupdate --list` deliberately hides whole-number macOS upgrades —
    /// it only reports patches within the version you're already on. The full
    /// installer list is the one place the command line admits a new major
    /// release exists.
    private static func majorUpgrade(_ best: (version: String, title: String),
                                     installedOS: String) -> UpdateItem? {
        guard Version.isNewer(best.version, than: installedOS) else { return nil }
        guard Version.bump(from: installedOS, to: best.version) == .major else { return nil }

        return UpdateItem(
            source: .macOSSystem,
            name: "\(best.title) (major upgrade)",
            installedVersion: installedOS,
            latestVersion: best.version,
            upgradeCommand: "softwareupdate --fetch-full-installer --full-installer-version \(Shell.quoteArgument(best.version))",
            infoURL: URL(string: "x-apple.systempreferences:com.apple.preferences.softwareupdate")
        )
    }

    static func bestFullInstaller(in output: String) -> (version: String, title: String)? {
        var best: (version: String, title: String)?
        for line in output.split(separator: "\n") {
            let text = line.trimmingCharacters(in: .whitespaces)
            guard text.hasPrefix("* Title:") else { continue }

            var title = "macOS"
            var version = ""
            for field in text.dropFirst(2).split(separator: ",") {
                let pair = field.split(separator: ":", maxSplits: 1).map {
                    $0.trimmingCharacters(in: .whitespaces)
                }
                guard pair.count == 2 else { continue }
                if pair[0] == "Title" { title = pair[1] }
                if pair[0] == "Version" { version = pair[1] }
            }
            guard !version.isEmpty else { continue }

            // The list includes every installer this Mac supports, older ones
            // included, so take the maximum rather than the first.
            if let current = best {
                if Version.isNewer(version, than: current.version) { best = (version, title) }
            } else {
                best = (version, title)
            }
        }

        return best
    }
}
