import Combine
import Foundation
#if canImport(Sparkle)
import Sparkle
#endif

/// The app opts in to notifications only. Each installation requires a user
/// decision because the optional iPad helper trusts one exact app signature.
@MainActor
final class UpdateService: ObservableObject {
    static let shared = UpdateService()

    @Published private(set) var available = false
    @Published var automatic = false {
        didSet {
            #if canImport(Sparkle)
            guard let updater = controller?.updater,
                  updater.automaticallyChecksForUpdates != automatic else { return }
            updater.automaticallyChecksForUpdates = automatic
            #endif
        }
    }

    #if canImport(Sparkle)
    private var controller: SPUStandardUpdaterController?
    #endif

    private init() {}

    // Called once at normal application launch. Merely displaying a settings
    // view or loading this class in a test must never start a scheduler.
    func start() {
        #if canImport(Sparkle)
        guard controller == nil,
              Bundle.main.bundleIdentifier == "local.dalba.SteamControllerMac",
              !CommandLine.arguments.contains("--test"),
              ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        let driver = SPUStandardUpdaterController(startingUpdater: false,
                                                  updaterDelegate: nil,
                                                  userDriverDelegate: nil)
        controller = driver
        driver.startUpdater()
        automatic = driver.updater.automaticallyChecksForUpdates
        available = true
        #endif
    }

    func check() {
        #if canImport(Sparkle)
        guard let controller, controller.updater.canCheckForUpdates else { return }
        controller.checkForUpdates(nil)
        #endif
    }
}
