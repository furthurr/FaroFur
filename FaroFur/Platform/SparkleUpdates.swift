import Combine
import Foundation
import Sparkle

/// Sparkle owns the interactive download, verification, installation and relaunch.
@MainActor
final class SparkleUpdates: ObservableObject {
    @Published private(set) var canCheckForUpdates = false
    private let controller: SPUStandardUpdaterController

    init?() {
        guard SignedUpdateChannel.isConfigured(info: Bundle.main.infoDictionary ?? [:]) else { return nil }
        controller = SPUStandardUpdaterController(
            startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil
        )
        controller.updater.publisher(for: \.canCheckForUpdates)
            .assign(to: &$canCheckForUpdates)
    }

    func checkForUpdates() {
        controller.checkForUpdates(nil)
    }
}
