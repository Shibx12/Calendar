import Foundation
import OSLog
import Sparkle

@MainActor
final class UpdateController {
    private let logger = Logger(subsystem: "com.benjamin.CalendarBar", category: "updates")
    private var controller: SPUStandardUpdaterController?

    init(bundle: Bundle = .main) {
        let publicKey = bundle.object(forInfoDictionaryKey: "SUPublicEDKey") as? String
        let feedURL = bundle.object(forInfoDictionaryKey: "SUFeedURL") as? String
        guard let publicKey,
              !publicKey.isEmpty,
              publicKey != "__SPARKLE_PUBLIC_KEY__",
              Data(base64Encoded: publicKey)?.count == 32,
              let feedURL,
              let feed = URL(string: feedURL),
              feed.scheme == "https" else {
            logger.notice("Automatic updates disabled because this is an unsigned local build")
            return
        }
        controller = SPUStandardUpdaterController(
            startingUpdater: true,
            updaterDelegate: nil,
            userDriverDelegate: nil
        )
        logger.info("Sparkle updater started")
    }

    var canCheckForUpdates: Bool {
        controller?.updater.canCheckForUpdates == true
    }

    func checkForUpdates() {
        controller?.checkForUpdates(nil)
    }
}
