import ScoutCore
import SwiftUI
import AppKit

enum DashboardPage: String, CaseIterable, Identifiable {
    static let defaultsKey = "dashboardPage"
    case home
    case updates
    case apps
    case security
    case history
    case timings
    case privacy
    case settings

    var id: String { rawValue }
    var title: String {
        switch self {
        case .home: "Home"
        case .updates: "Updates"
        case .apps: "Apps"
        case .security: "Security"
        case .history: "History"
        case .timings: "Scan Times"
        case .privacy: "Privacy"
        case .settings: "Settings"
        }
    }

    var symbol: String {
        switch self {
        case .home: "house"
        case .updates: "arrow.down.to.line"
        case .apps: "square.stack.3d.up"
        case .security: "shield"
        case .history: "clock"
        case .timings: "stopwatch"
        case .privacy: "hand.raised"
        case .settings: "gearshape"
        }
    }

    /// Pages in the sidebar, in the mockup's order. Scan Times and Privacy
    /// live under Settings.
    static let sidebar: [DashboardPage] = [.home, .updates, .apps, .security, .history, .settings]

    /// The sidebar item that stays highlighted for this page.
    var sidebarItem: DashboardPage {
        switch self {
        case .timings, .privacy: .settings
        default: self
        }
    }
}

@MainActor
struct DashboardView: View {
    @AppStorage(DashboardPage.defaultsKey) private var page = DashboardPage.home.rawValue
    @EnvironmentObject private var store: UpdateStore
    @ObservedObject private var security = SecurityChecks.shared

    private var current: DashboardPage { DashboardPage(rawValue: page) ?? .home }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            detail
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(GlassBackdrop())
        .scrollContentBackground(.hidden)
        .frame(minWidth: 900, minHeight: 600)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 10) {
                Image(nsImage: NSApplication.shared.applicationIconImage)
                    .resizable()
                    .frame(width: 30, height: 30)
                    .accessibilityHidden(true)
                Text("Update Scout").font(.title3.bold())
            }
            .padding(.horizontal, 8)
            .padding(.top, 8)
            .padding(.bottom, 14)

            ForEach(DashboardPage.sidebar) { item in
                SidebarItem(page: item, isSelected: item == current.sidebarItem, badge: badge(for: item)) {
                    page = item.rawValue
                }
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(width: 220)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(.ultraThinMaterial)
        .overlay(alignment: .trailing) {
            Rectangle().fill(Glass.rim).frame(width: 1)
        }
    }

    @ViewBuilder
    private var detail: some View {
        switch current {
        case .home: HomeView { page = $0.rawValue }
        case .updates: HomeView(mode: .all) { page = $0.rawValue }
        case .apps: panel(InstalledAppsView())
        case .security: panel(SecurityView())
        case .history: panel(HistoryView())
        case .settings, .timings, .privacy:
            VStack(spacing: 0) {
                Picker("Settings section", selection: $page) {
                    Text("General").tag(DashboardPage.settings.rawValue)
                    Text("Scan Times").tag(DashboardPage.timings.rawValue)
                    Text("Privacy").tag(DashboardPage.privacy.rawValue)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 360)
                .padding(.top, 16)
                switch current {
                case .timings: panel(ScanTimesView())
                case .privacy: panel(PrivacyView())
                default: panel(SettingsPane())
                }
            }
        }
    }

    /// Existing pages sit on one frosted card so they stay readable on the backdrop.
    private func panel(_ content: some View) -> some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .glassCard()
            .padding(16)
    }

    private func badge(for item: DashboardPage) -> Int {
        switch item {
        case .updates: store.snapshotDate == nil ? store.items.count : 0
        case .security: security.findings(for: SecurityChecks.candidates(in: store.items))?.count ?? 0
        default: 0
        }
    }
}

private struct SidebarItem: View {
    let page: DashboardPage
    let isSelected: Bool
    let badge: Int
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: page.symbol)
                    .font(.system(size: 14, weight: .medium))
                    .frame(width: 20)
                    .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                Text(page.title)
                    .font(.callout.weight(isSelected ? .semibold : .regular))
                Spacer(minLength: 4)
                if badge > 0 {
                    Text("\(badge)")
                        .font(.caption2.bold())
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.accentColor))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background {
                let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
                if isSelected {
                    shape.fill(.regularMaterial).overlay(shape.strokeBorder(Glass.rim))
                } else if hovering {
                    shape.fill(Color.primary.opacity(0.05))
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel(badge > 0 ? "\(page.title), \(badge)" : page.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

@MainActor
private struct InstalledAppsView: View {
    @EnvironmentObject private var store: UpdateStore
    @ObservedObject private var settings = UserSettings.shared
    @State private var apps: [InstalledApp] = []
    @State private var configuredGitHubIDs: Set<String> = []
    @State private var query = ""
    @State private var isLoading = true
    @State private var isCheckingAll = false
    @State private var lookupResults: [String: AppLookupResult] = [:]
    @State private var lookupError: String?
    @State private var confirmsBulkLookup = false

    @State private var showsOnlyUncheckable = false

    private var visibleApps: [InstalledApp] {
        var sorted = apps.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        if showsOnlyUncheckable { sorted = sorted.filter(cannotBeChecked) }
        guard !query.isEmpty else { return sorted }
        return sorted.filter {
            $0.name.localizedStandardContains(query)
                || $0.bundleID.localizedStandardContains(query)
                || $0.path.localizedStandardContains(query)
        }
    }

    /// Apps whose version nobody can confirm: no update mechanism we detect,
    /// and either no lookup has run or the lookup came back unverified.
    private func cannotBeChecked(_ app: InstalledApp) -> Bool {
        guard updateMechanism(for: app) == nil else { return false }
        guard let result = lookupResults[BulkAppLookup.identity(for: app)] else { return true }
        return result.status == .unverified
    }

    private var uncheckableApps: [InstalledApp] {
        apps.filter(cannotBeChecked)
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(isLoading ? "Finding installed apps…" : "\(apps.count) installed apps")
                        .font(.title2.bold())
                    Text("Versions are read directly from each app on this Mac.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    confirmsBulkLookup = true
                } label: {
                    if isCheckingAll {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Label("Check Unverified Apps", systemImage: "sparkles")
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(isLoading || apps.isEmpty || isCheckingAll)
                .help("Check unresolved apps with \(settings.bulkLookupProvider.title)")

                TextField("Search apps", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 240)
            }
            .padding()

            if !isLoading && !uncheckableApps.isEmpty {
                uncheckableBanner
            } else if showsOnlyUncheckable {
                // The banner owns the "Only these" toggle. If a lookup verifies
                // the last unverifiable app while it's on, the banner leaves and
                // takes the only way to switch it off with it.
                Color.clear.frame(height: 0).onAppear { showsOnlyUncheckable = false }
            }

            Divider()

            if isLoading {
                Spacer()
                ProgressView("Reading applications")
                Spacer()
            } else {
                List(visibleApps, id: \.path) { app in
                    HStack(spacing: 12) {
                        if let icon = AppIconLoader.shared.icon(atPath: app.path) {
                            Image(nsImage: icon)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: 34, height: 34)
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            Text(app.name).font(.body.bold())
                            Text("Version \(app.shortVersion) · \(coverage(for: app))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(app.path)
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)

                            if let result = lookupResults[BulkAppLookup.identity(for: app)] {
                                lookupSummary(result, installedVersion: app.shortVersion)
                            }
                        }

                        Spacer()

                        if let match = store.discoveries[app.path] {
                            Link("Source", destination: match.homepage)
                        }
                        if let search = WebSearch.releaseURL(for: app.name) {
                            Link("Search Web", destination: search)
                                .controlSize(.small)
                                .help("Search DuckDuckGo for \(app.name) release notes in your browser")
                                .accessibilityLabel("Search the web for \(app.name) updates")
                        }

                        if let url = lookupResults[BulkAppLookup.identity(for: app)]?.sourceURL {
                            Button("Source") { NSWorkspace.shared.open(url) }
                                .controlSize(.small)
                        }
                    }
                    .padding(.vertical, 3)
                }
            }
        }
        .task {
            let result = await Shell.offPool {
                (AppInventory.scan(), GitHubAppProvider.configuredBundleIDs())
            }
            apps = result.0
            configuredGitHubIDs = result.1
            isLoading = false
        }
        .alert("Check apps that need a manual update?", isPresented: $confirmsBulkLookup) {
            Button("Cancel", role: .cancel) {}
            Button("Check with \(settings.bulkLookupProvider.title)") { checkAllApps() }
                .disabled(unidentifiedApps.isEmpty)
        } message: {
            // Names and versions only — `BulkAppLookup.identity` deliberately
            // never emits a filesystem path, so this stays true.
            Text(unidentifiedApps.isEmpty
                 ? "Every installed app already has a known update mechanism, so there is nothing to look up."
                 : "This sends the name and installed version of \(unidentifiedApps.count) app\(unidentifiedApps.count == 1 ? "" : "s") — the ones with no update mechanism we can detect — to \(settings.bulkLookupProvider.title). No file paths or personal data are sent. Apps already covered by Homebrew, the App Store, or an update feed are not included.")
        }
        .alert("Automatic check failed", isPresented: Binding(
            get: { lookupError != nil },
            set: { if !$0 { lookupError = nil } }
        )) {
            Button("OK", role: .cancel) { lookupError = nil }
        } message: {
            Text(lookupError ?? "Unknown error")
        }
    }

    /// The apps nobody can verify, called out rather than left buried in a long
    /// list — these are the only ones the user has to go and check by hand.
    private var uncheckableBanner: some View {
        // Computed once: `uncheckableApps` stats every app on disk, and the
        // banner referenced it six times per body evaluation — on every
        // keystroke in the search field.
        let uncheckable = uncheckableApps

        return HStack(alignment: .firstTextBaseline, spacing: Theme.Space.inner) {
            Image(systemName: "questionmark.circle.fill")
                .foregroundStyle(.orange)

            VStack(alignment: .leading, spacing: 2) {
                Text("\(uncheckable.count) app\(uncheckable.count == 1 ? "" : "s") can't be checked automatically")
                    .font(.callout.bold())
                Text(uncheckable.prefix(4).map { "\($0.name) \($0.shortVersion)" }
                        .joined(separator: " · ")
                     + (uncheckable.count > 4 ? " and \(uncheckable.count - 4) more" : ""))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Spacer()

            Toggle("Only these", isOn: $showsOnlyUncheckable)
                .toggleStyle(.switch)
                .controlSize(.small)

            Button("Copy List") { copyUncheckableList() }
                .controlSize(.small)
                .help("Copy every unverifiable app and its installed version")
        }
        .padding(.horizontal)
        .padding(.bottom, Theme.Space.row)
    }

    private func copyUncheckableList() {
        let lines = uncheckableApps.map { app -> String in
            let mechanism = lookupResults[BulkAppLookup.identity(for: app)] == nil
                ? "no update mechanism detected"
                : "version could not be verified"
            return "\(app.name)\t\(app.shortVersion)\t\(mechanism)"
        }
        let text = """
        Apps requiring a manual update check — \(uncheckableApps.count) total
        Name\tInstalled version\tReason

        \(lines.joined(separator: "\n"))
        """
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    @ViewBuilder
    private func lookupSummary(_ result: AppLookupResult, installedVersion: String) -> some View {
        let color: Color = result.status == .updateAvailable
            ? .orange
            : (result.status == .upToDate ? .green : .secondary)
        HStack(spacing: Theme.Space.tight) {
            Image(systemName: result.status == .updateAvailable
                  ? "arrow.down.circle.fill"
                  : (result.status == .upToDate ? "checkmark.circle.fill" : "questionmark.circle"))
            // These apps have no update mechanism we can drive, so the actionable
            // wording is what to do by hand — not just what the latest version is.
            Text(headline(for: result, installedVersion: installedVersion))
        }
        .font(.caption)
        .foregroundStyle(color)

        Text(result.summary)
            .font(.caption2)
            .foregroundStyle(.secondary)
            .lineLimit(2)
    }

    private func headline(for result: AppLookupResult, installedVersion: String) -> String {
        switch result.status {
        case .updateAvailable:
            guard let latest = result.latestVersion else { return "Update available — install it manually" }
            return "Update manually: \(installedVersion) → \(latest)"
        case .upToDate:
            return result.latestVersion.map { "Up to date (\($0))" } ?? "Up to date"
        case .unverified:
            return "Could not verify a current version"
        }
    }

    private func checkAllApps() {
        // Belt and braces behind the alert's `.disabled`: with an empty list,
        // `BulkAppLookup.check` validates credentials first and would report a
        // missing API key rather than "nothing to do".
        guard !unidentifiedApps.isEmpty else { return }
        isCheckingAll = true
        lookupError = nil
        Task {
            do {
                lookupResults = try await BulkAppLookup.check(
                    apps: unidentifiedApps,
                    provider: settings.bulkLookupProvider,
                    prompt: settings.bulkLookupPrompt,
                    googleEngineID: settings.googleSearchEngineID,
                    anthropicModel: settings.anthropicModel,
                    customEndpoint: settings.customAIEndpoint,
                    customModel: settings.customAIModel
                )
            } catch {
                lookupError = error.localizedDescription
            }
            isCheckingAll = false
        }
    }

    private func coverage(for app: InstalledApp) -> String {
        updateMechanism(for: app) ?? "manual check recommended"
    }

    /// How this app keeps itself current, or nil if nothing we know about does.
    private func updateMechanism(for app: InstalledApp) -> String? {
        if let match = store.discoveries[app.path] {
            return "\(match.confidence) · latest \(match.version)"
        }
        if app.feedURL?.scheme?.lowercased() == "https" { return "automatic update feed" }
        if Registries.officialAppBundleIDs.contains(app.bundleID) { return "official vendor releases" }
        if FileManager.default.fileExists(atPath: "\(app.path)/Contents/_MASReceipt/receipt") {
            return "Mac App Store"
        }
        if configuredGitHubIDs.contains(app.bundleID) { return "GitHub release" }
        if HomebrewProvider.managesApp(at: app.path) { return "Homebrew" }
        return nil
    }

    /// The apps worth asking about: everything already covered by a feed, a
    /// package manager, or the App Store is tracked accurately for free, so
    /// sending it to an AI service costs tokens and tells us nothing new.
    private var unidentifiedApps: [InstalledApp] {
        apps.filter { updateMechanism(for: $0) == nil }
    }
}

enum AppVersionLookup {
    static func searchWeb(for issue: ScanIssue) {
        guard let name = issue.subject else { return }
        searchWeb(name: name, installedVersion: installedVersion(in: issue.message))
    }

    static func askChatGPT(about issue: ScanIssue) {
        guard let name = issue.subject else { return }
        askChatGPT(name: name, installedVersion: installedVersion(in: issue.message))
    }

    static func searchWeb(name: String, installedVersion: String) {
        open(base: "https://www.google.com/search", parameter: "q", value: query(name, installedVersion))
    }

    static func askChatGPT(name: String, installedVersion: String) {
        let prompt = "Find the latest stable macOS version of \(name). I have version \(installedVersion). Use the official vendor or release page and give me its link."
        open(base: "https://chatgpt.com/", parameter: "q", value: prompt)
    }

    private static func query(_ name: String, _ installedVersion: String) -> String {
        "\(name) latest stable macOS version official release (installed \(installedVersion))"
    }

    private static func installedVersion(in message: String) -> String {
        message.split(separator: " ").dropFirst().first.map(String.init) ?? "unknown"
    }

    private static func open(base: String, parameter: String, value: String) {
        guard var components = URLComponents(string: base) else { return }
        components.queryItems = [URLQueryItem(name: parameter, value: value)]
        guard let url = components.url else { return }
        NSWorkspace.shared.open(url)
    }
}

private struct ScanTimesView: View {
    @EnvironmentObject private var store: UpdateStore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Scan Times").font(.title2.bold())
                Spacer()
                if let seconds = store.scanSeconds {
                    Text(String(format: "Total %.2f s", seconds)).monospacedDigit()
                }
                Button("Check Now", action: store.refresh)
                    .disabled(store.isScanning || store.isUpdating)
            }
            Text(store.isScanning ? store.progressLabel :
                "Sources run in parallel, so their times can add up to more than the total.")
                .foregroundStyle(.secondary)
            if store.reports.isEmpty {
                Spacer()
                Text(store.isScanning ? "Waiting for the first source…" : "No results this session.")
                    .frame(maxWidth: .infinity)
                Spacer()
            } else {
                List(store.reports.sorted { $0.seconds > $1.seconds }, id: \.kind) { report in
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(report.kind == .homebrewFormula ? "Homebrew" : report.kind.title)
                            if report.kind == .macOSSystem {
                                let reused = report.result.reusedChecks
                                if let date = reused[.patches] {
                                    Text("Patches cached from \(date.formatted(date: .abbreviated, time: .shortened))")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                if let date = reused[.installers] {
                                    Text("Major upgrades cached from \(date.formatted(date: .abbreviated, time: .shortened))")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            let health = store.sourceHealth.entries[report.kind]
                            if let failed = health?.lastFailure, !report.failed {
                                Text("Last failure \(failed.formatted(date: .abbreviated, time: .shortened))")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            if report.failed {
                                let messages = report.result.issues
                                    .filter { $0.severity == .failed }.map(\.message)
                                Text(messages.joined(separator: " "))
                                    .font(.caption).foregroundStyle(.orange)
                                    .lineLimit(3).textSelection(.enabled)
                                Text(Self.lastSuccessLabel(health?.lastSuccess))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Text(report.failed ? "Incomplete" : "\(report.result.items.count) updates")
                            .foregroundStyle(.secondary)
                        Text(String(format: "%.2f s", report.seconds))
                            .monospacedDigit().frame(width: 100, alignment: .trailing)
                    }
                }
            }
        }.padding()
    }

    static func lastSuccessLabel(_ date: Date?) -> String {
        guard let date else { return "No successful check recorded yet." }
        return "Last succeeded \(date.formatted(date: .abbreviated, time: .shortened))."
    }
}
