import ScoutCore
import Foundation
/// Updates from one source, ready for a `ForEach`.
///
/// A named type rather than a tuple: Swift key paths can't address tuple
/// elements, so `ForEach` over an array of tuples doesn't compile. `id` is the
/// group key — a source's raw value for built-ins, `custom|<tool id>` otherwise.
struct SourceGroup: Identifiable {
    /// Stable across launches — this is also the collapse-state key.
    let id: String
    let kind: SourceKind
    let title: String
    let items: [UpdateItem]

    var symbol: String { kind.symbol }
    var rank: Int { kind.rank }
}

/// A toggleable source in Settings, and whether its backing tool exists.
struct SourceOption: Identifiable, Sendable {
    let kind: SourceKind
    let installed: Bool
    var id: SourceKind { kind }
}

extension Array where Element == UpdateItem {
    /// A single command such as `rustup update` may represent several rows.
    /// Update All should run it once, not once per reported toolchain.
    var uniqueByCommand: [UpdateItem] {
        var commands = Set<String>()
        return filter { item in
            guard let command = item.upgradeCommand else { return false }
            return commands.insert(command).inserted
        }
    }
}
