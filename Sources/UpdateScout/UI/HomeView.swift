import ScoutCore
import SwiftUI

/// The dashboard's overview: a summary row, then every pending update with
/// the same row, confirmation and progress UI as the menu.
@MainActor
struct HomeView: View {
    @EnvironmentObject private var store: UpdateStore
    @ObservedObject private var security = SecurityChecks.shared
    @State private var prompt: UpdatePrompt?
    @State private var copiedItemID: String?

    let open: (DashboardPage) -> Void

    private var runnable: [UpdateItem] {
        store.isScanning ? [] : store.items.filter(store.canRunUpdate).uniqueByCommand
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            summary

            if let progress = store.updateProgress {
                UpdateProgressBar(progress: progress) { store.cancelUpdates() }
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
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Updates for your Mac").font(.system(size: 30, weight: .bold, design: .rounded))
                Text(subtitle).foregroundStyle(.secondary)
            }
            Spacer()
            Group {
                if store.isScanning {
                    Button("Stop", systemImage: "stop.fill", action: store.cancelScan)
                } else {
                    Button("Check Now", systemImage: "arrow.clockwise", action: store.refresh)
                        .disabled(store.isUpdating)
                }
            }
            .buttonStyle(GlassPillButtonStyle())
            Group {
                if store.isUpdating {
                    Button("Stop Updates", systemImage: "stop.fill", action: store.cancelUpdates)
                } else {
                    Button("Update All", systemImage: "arrow.down.to.line") { request(runnable) }
                        .disabled(runnable.isEmpty)
                        .help(runnable.isEmpty ? "No update can run here right now" : "Run all \(runnable.count) updates inside Update Scout")
                }
            }
            .buttonStyle(GlassPillButtonStyle(prominent: true))
        }
    }

    private var subtitle: String {
        if store.isScanning { return store.progressLabel.isEmpty ? "Checking…" : "Checking \(store.progressLabel)…" }
        if let date = store.snapshotDate {
            return "Saved results from \(date.formatted(date: .abbreviated, time: .shortened)). Check now to enable updates."
        }
        let count = store.items.count
        let updates = count == 1 ? "1 update available" : "\(count) updates available"
        guard let last = store.lastScan else { return updates }
        return "\(updates) · checked \(last.formatted(.relative(presentation: .named)))"
    }

    // MARK: - Summary

    private var summary: some View {
        let candidates = SecurityChecks.candidates(in: store.items)
        let findings = security.findings(for: candidates)
        let failed = store.reports.filter(\.failed).count

        return HStack(spacing: 12) {
            SummaryTile(value: "\(store.items.count)",
                        label: store.items.count == 1 ? "Update" : "Updates",
                        symbol: "arrow.down.circle.fill", tint: .accentColor)

            if let findings {
                SummaryTile(value: "\(findings.count)",
                            label: findings.count == 1 ? "Security advisory" : "Security advisories",
                            symbol: findings.isEmpty ? "checkmark.shield.fill" : "exclamationmark.shield.fill",
                            tint: findings.isEmpty ? .green : .red) { open(.security) }
            } else {
                SummaryTile(value: candidates.isEmpty ? "–" : "\(candidates.count)",
                            label: candidates.isEmpty ? "No packages to check" : "Packages not checked yet",
                            symbol: "shield", tint: .secondary) { open(.security) }
            }

            if store.reports.isEmpty {
                SummaryTile(value: "–", label: "Sources not checked", symbol: "stopwatch", tint: .secondary) {
                    open(.timings)
                }
            } else {
                SummaryTile(value: "\(store.reports.count - failed)/\(store.reports.count)",
                            label: failed == 0 ? "Sources checked" : "Sources checked, \(failed) failed",
                            symbol: failed == 0 ? "checkmark.circle.fill" : "exclamationmark.triangle.fill",
                            tint: failed == 0 ? .green : .orange) { open(.timings) }
            }
        }
    }

    // MARK: - Updates

    @ViewBuilder
    private var updates: some View {
        let groups = store.groupedItems(matching: "")
        if groups.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: store.isScanning ? "hourglass" : "checkmark.seal")
                    .font(.system(size: 36)).foregroundStyle(.secondary)
                Text(store.isScanning ? "Looking for updates…" : "Everything is up to date")
                    .font(.title3)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                    ForEach(groups) { group in
                        Section {
                            ForEach(group.items) { item in
                                row(item)
                                Divider().padding(.leading, 12)
                            }
                        } header: {
                            Label(group.title, systemImage: group.symbol)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .textCase(.uppercase)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(.ultraThinMaterial)
                        }
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: Glass.radius, style: .continuous))
            .glassCard()
        }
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
            onIgnore: { store.ignore(item) }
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

/// One number in the Home summary row. Tappable tiles open the page behind them.
private struct SummaryTile: View {
    let value: String
    let label: String
    let symbol: String
    let tint: Color
    var action: (() -> Void)?

    var body: some View {
        if let action {
            Button(action: action) { content }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
        } else {
            content.accessibilityElement(children: .combine)
        }
    }

    private var content: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 48, height: 48)
                .background(Circle().fill(tint.opacity(0.16)))
                .overlay(Circle().strokeBorder(Glass.rim))
            VStack(alignment: .leading, spacing: 2) {
                Text(value).font(.system(size: 28, weight: .bold, design: .rounded)).monospacedDigit()
                Text(label).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 0)
            if action != nil {
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 84)
        .glassCard()
        .contentShape(RoundedRectangle(cornerRadius: Glass.radius))
    }
}
