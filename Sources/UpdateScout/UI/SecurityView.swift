import SwiftUI
import ScoutCore

struct SecurityView: View {
    @EnvironmentObject private var store: UpdateStore
    @ObservedObject private var checks = SecurityChecks.shared

    private var candidates: [Advisories.Candidate] { SecurityChecks.candidates(in: store.items) }
    private var findings: [Advisories.Finding] { checks.findings(for: candidates) ?? [] }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Package advisories").font(.title2.bold())
                Spacer()
                Button(checks.isChecking ? "Checking…" : "Check with OSV") { checks.start(candidates) }
                    .disabled(checks.isChecking || candidates.isEmpty || store.isScanning || store.snapshotDate != nil)
            }
            Text("Checks installed versions in the current update list for npm, PyPI, RubyGems, crates.io and Packagist. This is a partial check. It excludes apps, macOS, Homebrew and packages without pending updates.")
            Text("Only the names, ecosystems and versions below are sent to api.osv.dev when you click Check with OSV.")
                .foregroundStyle(.secondary)
            if !checks.status.isEmpty { Text(checks.status).bold() }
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
        .onChange(of: candidates) { current in
            // A check against a different package list no longer applies.
            if let checked = checks.checked, checked != Set(current) { checks.reset() }
        }
    }
}
