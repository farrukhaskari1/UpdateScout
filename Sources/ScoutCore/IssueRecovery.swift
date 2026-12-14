import Foundation

/// A safe way to resolve a skipped source without modifying protected system
/// runtimes. The optional command is confirmed before execution.
package struct IssueRecovery: Hashable, Sendable {
    package let label: String
    package let command: String?
    package let disablesSource: SourceKind?
    package let enablesSource: SourceKind?

    package init(
        label: String,
        command: String? = nil,
        disablesSource: SourceKind? = nil,
        enablesSource: SourceKind? = nil
    ) {
        self.label = label
        self.command = command
        self.disablesSource = disablesSource
        self.enablesSource = enablesSource
    }
}
