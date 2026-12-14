import Foundation

/// The continuation runs the rest of the scan once cask ownership is known.
package protocol CaskInventoryProvider: UpdateProvider {
    func prepareInventory() async -> any UpdateProvider
}

package struct ProviderReport: Sendable {
    package let kind: SourceKind
    package let result: ScanResult
    package let seconds: Double
    package var failed: Bool { result.issues.contains { $0.severity == .failed } }
}

package enum ScanScheduler {
    private enum Event: Sendable {
        case ready(any UpdateProvider, ContinuousClock.Instant)
        case finished(ProviderReport)
    }

    @MainActor
    package static func run(_ providers: [any UpdateProvider], limit: Int = 4,
                    onResult: (ProviderReport) -> Void) async {
        precondition(limit > 0)
        var queue = providers
        let inventory = queue.firstIndex { $0 is any CaskInventoryProvider }
        var waiting: [any UpdateProvider] = []
        if let inventory {
            let brew = queue.remove(at: inventory)
            waiting = queue.filter { $0.kind == .sparkleApp }
            queue.removeAll { $0.kind == .sparkleApp }
            queue.insert(brew, at: 0)
        }
        await withTaskGroup(of: Event.self) { group in
            var active = 0
            var started: ContinuousClock.Instant?
            while !Task.isCancelled {
                while active < limit && !queue.isEmpty && !Task.isCancelled {
                    let provider = queue.removeFirst()
                    let initial = provider.kind == .homebrewFormula ? started : nil
                    active += 1
                    group.addTask {
                        let begin = initial ?? .now
                        if initial == nil, let brew = provider as? any CaskInventoryProvider {
                            return .ready(await brew.prepareInventory(), begin)
                        }
                        let result = await provider.scan()
                        let elapsed = begin.duration(to: .now).components
                        return .finished(ProviderReport(kind: provider.kind, result: result,
                            seconds: Double(elapsed.seconds) + Double(elapsed.attoseconds) / 1e18))
                    }
                }
                guard let event = await group.next(), !Task.isCancelled else { break }
                active -= 1
                switch event {
                case .ready(let continuation, let begin):
                    started = begin
                    queue.insert(contentsOf: [continuation] + waiting, at: 0)
                case .finished(let report):
                    onResult(report)
                }
            }
            group.cancelAll()
        }
    }
}
