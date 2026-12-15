import Combine
import Foundation
import Sparkle

@MainActor
final class OrbitUpdates: ObservableObject {
    static let shared = OrbitUpdates()

    @Published private(set) var canCheckForUpdates = false
    @Published private(set) var isAvailable = false
    private var controller: SPUStandardUpdaterController?
    private var availabilityObservation: AnyCancellable?

    private init() {}

    func start() {
        guard controller == nil, Self.hasReleaseConfiguration(Bundle.main.infoDictionary ?? [:]) else { return }

        let controller = SPUStandardUpdaterController(
            startingUpdater: false, updaterDelegate: nil, userDriverDelegate: nil
        )
        do {
            try controller.updater.start()
        } catch {
            NSLog("Orbit updates could not start: %@", error.localizedDescription)
            return
        }
        self.controller = controller
        isAvailable = true
        availabilityObservation = controller.updater.publisher(for: \.canCheckForUpdates)
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] available in self?.canCheckForUpdates = available }
    }

    func checkForUpdates() {
        guard let updater = controller?.updater, updater.canCheckForUpdates else { return }
        updater.checkForUpdates()
    }

    nonisolated static func hasReleaseConfiguration(_ info: [String: Any]) -> Bool {
        guard let feed = info["SUFeedURL"] as? String,
              let url = URLComponents(string: feed),
              url.scheme?.lowercased() == "https",
              let host = url.host, !host.isEmpty,
              url.user == nil, url.password == nil, url.fragment == nil,
              let publicKey = info["SUPublicEDKey"] as? String,
              Data(base64Encoded: publicKey)?.count == 32 else { return false }
        return true
    }
}
