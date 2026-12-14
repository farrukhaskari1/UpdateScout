import ScoutCore
import SwiftUI

/// The latest OSV check for this launch, shared by the Security page, the
/// sidebar badge and the Home summary. Results only count while the update
/// list still holds exactly the packages they were checked against.
@MainActor
final class SecurityChecks: ObservableObject {
    static let shared = SecurityChecks()

    @Published private(set) var isChecking = false
    @Published private(set) var status = ""
    @Published private(set) var findings: [Advisories.Finding] = []
    @Published private(set) var checked: Set<Advisories.Candidate>?
    private var query: Task<Void, Never>?

    static func candidates(in items: [UpdateItem]) -> [Advisories.Candidate] {
        Array(Set(items.compactMap(Advisories.Candidate.init))).sorted { $0.label < $1.label }
    }

    /// nil when no completed check matches the current candidates.
    func findings(for candidates: [Advisories.Candidate]) -> [Advisories.Finding]? {
        guard let checked, checked == Set(candidates) else { return nil }
        return findings
    }

    func reset() {
        query?.cancel()
        query = nil
        isChecking = false
        status = ""
        findings = []
        checked = nil
    }

    func start(_ batch: [Advisories.Candidate]) {
        reset()
        isChecking = true
        query = Task {
            do {
                let matches = try await Advisories.query(batch)
                guard !Task.isCancelled else { return }
                findings = matches
                checked = Set(batch)
                status = "\(matches.count) advisory matches for \(batch.count) checked packages."
            } catch {
                guard !Task.isCancelled else { return }
                status = "Incomplete OSV check. " + error.localizedDescription
            }
            isChecking = false
        }
    }
}
