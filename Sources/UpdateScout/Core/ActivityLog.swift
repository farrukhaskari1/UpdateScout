import ScoutCore
import Foundation

struct ActivityEntry: Codable, Identifiable, Sendable {
    static let file = URL.applicationSupportDirectory.appending(path: "UpdateScout/activity.json")
    let id: UUID
    let date: Date
    let title: String
    let details: [String]
    let seconds: Double?

    init(_ title: String, details: [String], seconds: Double? = nil) {
        self.id = UUID()
        self.date = .now
        self.title = title
        self.details = details
        self.seconds = seconds
    }

    static func scan(_ reports: [ProviderReport], seconds: Double, count: Int, previous: Double?) -> Self {
        let failures = reports.filter(\.failed).count
        var lines = reports.sorted { $0.seconds > $1.seconds }.map { report in
            let status = report.failed ? "incomplete" :
                report.result.reusedChecks.isEmpty ? "checked" : "cache used"
            return "\(report.kind.title) · \(String(format: "%.2f", report.seconds)) s · \(status) · \(report.result.items.count) updates"
        }
        if let previous {
            lines.insert(String(format: "%+.2f s since previous scan", seconds - previous), at: 0)
        }
        return Self(String(format: "Scan · %.2f s · %d updates · %d incomplete", seconds, count, failures),
                    details: lines, seconds: seconds)
    }

    static func update(_ item: UpdateItem, state: UpdateExecutionState) -> Self {
        let outcome: String
        switch state {
        case .succeeded: outcome = "Command succeeded"
        case .permissionRequired: outcome = "Permission required"
        case .stopped: outcome = "Stopped"
        default: outcome = "Command failed"
        }
        return Self("\(outcome) · \(item.name)", details: [item.source.title, item.versionSummary])
    }
}
