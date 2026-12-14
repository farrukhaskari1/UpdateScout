import ScoutCore
import SwiftUI

/// Home and Updates share one view. Home is the mockup's overview: title,
/// Update All, three stat cards, then the first few updates in one card.
/// Updates lists everything.
@MainActor
struct HomeView: View {
    enum Mode { case home, all }

    @EnvironmentObject private var store: UpdateStore
    @ObservedObject private var security = SecurityChecks.shared
    @State private var prompt: UpdatePrompt?
    @State private var copiedItemID: String?

    var mode: Mode = .home
    let open: (DashboardPage) -> Void

    /// How many rows Home shows before "Show all".
    static let homeLimit = 6

    private var runnable: [UpdateItem] {
        store.isScanning ? [] : store.items.filter(store.canRunUpdate).uniqueByCommand
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            header
            if mode == .home { summary }

            if let progress = store.updateProgress {
                UpdateProgressBar(progress: progress) { store.cancelUpdates() }
                    .padding(12)
                    .glassCard()
            }

            updates

            if let prompt {
                UpdateConfirmationBar(prompt: prompt, onConfirm: confirm) {
                    withAnimation(.easeInOut(duration: 0.15)) { self.prompt = nil }
                }
                .padding(12)
                .glassCard()
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .padding(.horizontal, 28)
        .padding(.top, 20)
        .padding(.bottom, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 6) {
                Text(mode == .home ? "Updates for your Mac" : "All Updates")
                    .font(.system(size: 28, weight: .bold))
                Text(subtitle)
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            HStack(spacing: 10) {
                if store.isScanning {
                    IconButton(systemName: "stop.fill", help: "Stop checking", isDestructive: true,
                               action: store.cancelScan)
                } else {
                    IconButton(systemName: "arrow.clockwise", help: "Check for updates now",
                               action: store.refresh)
                        .disabled(store.isUpdating)
                }
                if store.isUpdating {
                    Button("Stop Updates", systemImage: "stop.fill", action: store.cancelUpdates)
                        .buttonStyle(GlassPillButtonStyle())
                } else {
                    Button("Update All", systemImage: "arrow.down.to.line") { request(runnable) }
                        .buttonStyle(GlassPillButtonStyle(prominent: true))
                        .disabled(runnable.isEmpty)
                        .help(runnable.isEmpty ? "No update can run here right now"
                                               : "Run all \(runnable.count) updates inside Update Scout")
                }
            }
        }
    }

    private var subtitle: String {
        if store.isScanning { return store.progressLabel.isEmpty ? "Checking…" : "Checking \(store.progressLabel)…" }
        if let date = store.snapshotDate {
            return "Saved results from \(date.formatted(date: .abbreviated, time: .shortened)). Check now to enable updates."
        }
        switch store.items.count {
        case 0: return store.hasCompletedScanThisLaunch ? "Everything is up to date" : "Check your apps and tools for updates"
        case 1: return "1 app can be updated"
        case let count: return "\(count) apps can be updated"
        }
    }

    // MARK: - Stat cards

    private var summary: some View {
        let candidates = SecurityChecks.candidates(in: store.items)
        let findings = security.findings(for: candidates)
        let upToDate = store.reports.filter { !$0.failed && $0.result.items.isEmpty }.count

        return HStack(spacing: 14) {
            StatCard(value: "\(store.items.count)", label: "Updates",
                     symbol: "arrow.down.to.line", tint: .accentColor) { open(.updates) }
            StatCard(value: findings.map { "\($0.count)" } ?? "–",
                     label: findings == nil ? "Security · not checked" : "Security",
                     symbol: "checkmark.shield", tint: findings?.isEmpty == false ? .red : .accentColor) {
                open(.security)
            }
            StatCard(value: store.reports.isEmpty ? "–" : "\(upToDate)",
                     label: "Up to Date", symbol: "checkmark", tint: .green) { open(.timings) }
                .help("Sources checked with nothing to update")
        }
    }

    // MARK: - Update list

    @ViewBuilder
    private var updates: some View {
        let all = store.groupedItems(matching: "").flatMap(\.items)
        let shown = mode == .home ? Array(all.prefix(Self.homeLimit)) : all

        if all.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: store.isScanning ? "hourglass" : "checkmark.seal.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(store.isScanning ? Color.secondary : Color.green)
                Text(store.isScanning ? "Looking for updates…" : "Everything is up to date")
                    .font(.title3.weight(.semibold))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 40)
            .glassCard()
            Spacer(minLength: 0)
        } else {
            VStack(spacing: 0) {
                if mode == .home {
                    rows(shown)
                } else {
                    ScrollView { rows(shown) }
                }
                if mode == .home && all.count > shown.count {
                    Divider().opacity(0.6)
                    Button("Show all \(all.count) updates") { open(.updates) }
                        .buttonStyle(.plain)
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity)
                }
            }
            .glassCard()
            Spacer(minLength: 0)
        }
    }

    private func rows(_ items: [UpdateItem]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                if index > 0 { Divider().padding(.leading, 64).opacity(0.6) }
                row(item)
            }
        }
        .padding(.vertical, 6)
    }

    private func row(_ item: UpdateItem) -> some View {
        UpdateRow(
            item: item,
            executionState: store.updateState(for: item),
            updatesDisabled: store.isScanning || store.isUpdating,
            justCopied: copiedItemID == item.id,
            onUpdate: { request([item]) },
            onCopy: { copy(item) },
            onOpen: { store.openInfo(for: item) },
            onIgnore: { store.ignore(item) },
            layout: .wide
        )
    }

    // MARK: - Actions

    private func request(_ items: [UpdateItem]) {
        let next = UpdatePrompt.confirmation(for: items)
        guard !next.items.isEmpty else { return }
        withAnimation(.easeInOut(duration: 0.15)) { prompt = next }
    }

    private func confirm() {
        guard let prompt else { return }
        withAnimation(.easeInOut(duration: 0.15)) { self.prompt = nil }
        switch prompt {
        case .updates(let items): store.startUpdates(items)
        case .recovery(let issue): store.startRecovery(issue)
        }
    }

    private func copy(_ item: UpdateItem) {
        store.copyCommand(for: item)
        copiedItemID = item.id
        Task {
            try? await Task.sleep(for: .seconds(1.4))
            if copiedItemID == item.id { copiedItemID = nil }
        }
    }
}

/// One of the three cards under the title: big icon, number, label.
private struct StatCard: View {
    let value: String
    let label: String
    let symbol: String
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 0) {
                    Text(value)
                        .font(.system(size: 26, weight: .bold))
                        .monospacedDigit()
                    Text(label)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity)
            .glassCard()
            .contentShape(RoundedRectangle(cornerRadius: Glass.radius))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}
