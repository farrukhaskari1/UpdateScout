import SwiftUI
import ScoutCore

struct SecurityView: View {
    @EnvironmentObject private var store: UpdateStore
    @State private var checking = false
    @State private var findings: [Advisories.Finding] = []
    @State private var status = ""
    @State private var query: Task<Void, Never>?

    private var candidates: [Advisories.Candidate] {
        Array(Set(store.items.compactMap(Advisories.Candidate.init))).sorted { $0.label < $1.label }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Package advisories").font(.title2.bold())
                Spacer()
                Button(checking ? "Checking…" : "Check with OSV") { start(candidates) }
                    .disabled(checking || candidates.isEmpty || store.isScanning || store.snapshotDate != nil)
            }
            Text("Checks installed versions in the current update list for npm, PyPI, RubyGems, crates.io and Packagist. This is a partial check. It excludes apps, macOS, Homebrew and packages without pending updates.")
            Text("Only the names, ecosystems and versions below are sent to api.osv.dev when you click Check with OSV.")
                .foregroundStyle(.secondary)
            if !status.isEmpty { Text(status).bold() }
            if store.isScanning || store.snapshotDate != nil || !store.hasCompletedScanThisLaunch {
                Button("Run a fresh scan", action: store.refresh).disabled(store.isScanning || store.isUpdating)
            } else if candidates.isEmpty {
                Text("No supported packages in the current update list.").foregroundStyle(.secondary)
            }
            List {
                if !findings.isEmpty {
                    Section("Matching advisories") {
                        ForEach(findings) { finding in
                            Link("\(finding.advisory) · \(finding.candidate.label)", destination: finding.url)
                        }
                    }
                }
                Section("Packages to check (\(candidates.count))") {
                    ForEach(candidates, id: \.self) { Text($0.label) }
                }
            }
        }
        .padding()
        .onChange(of: candidates) { _ in reset() }
        .onDisappear { reset() }
    }

    private func reset() {
        query?.cancel()
        checking = false
        status = ""
        findings = []
    }

    private func start(_ batch: [Advisories.Candidate]) {
        reset()
        checking = true
        query = Task {
            do {
                let matches = try await Advisories.query(batch)
                guard !Task.isCancelled else { return }
                findings = matches
                status = "\(matches.count) advisory matches for \(batch.count) checked packages."
            } catch {
                guard !Task.isCancelled else { return }
                status = "Incomplete OSV check. " + error.localizedDescription
            }
            checking = false
        }
    }
}
