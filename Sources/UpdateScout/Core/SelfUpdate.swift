import Foundation
import Sparkle

/// Only official builds contain the appcast address and publisher key.
@MainActor
final class SelfUpdate {
    static let shared = SelfUpdate()
    private(set) var controller: SPUStandardUpdaterController?

    func start() {
        guard Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") != nil,
              Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") != nil,
              controller == nil else { return }
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil,
                                                 userDriverDelegate: nil)
    }
}
