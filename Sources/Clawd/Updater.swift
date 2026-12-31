import AppKit
import Sparkle

/// The update controls, as the Settings window sees them. Tests pass fakes.
struct UpdateControls {
    var checksAutomatically: () -> Bool
    var setChecksAutomatically: (Bool) -> Void
    /// Download and install without asking. Needs automatic checks.
    var installsAutomatically: () -> Bool
    var setInstallsAutomatically: (Bool) -> Void
    var lastCheck: () -> Date?
    /// Looks for an update now and shows what it finds.
    var checkNow: () -> Void
}

/// Keeps Claudios up to date from its GitHub releases, using Sparkle: a daily
/// look at the feed (`SUFeedURL`), then Sparkle's own windows to download,
/// verify, install and relaunch. See docs/auto-updates.md.
///
/// Claudios has no Dock icon, so an update found in the background would open a
/// window behind everything else. It waits in the menu bar instead, unless
/// the menu bar icon is hidden.
final class Updater: NSObject, SPUUpdaterDelegate, SPUStandardUserDriverDelegate {

    struct Hooks {
        /// The menu bar icon shows, so an update can wait there.
        var canRemindInMenuBar: () -> Bool
        /// Restarting now wouldn't interrupt anything.
        var canRestart: () -> Bool
        /// `waitingVersion` changed.
        var onChange: () -> Void
    }

    private let hooks: Hooks
    private var controller: SPUStandardUpdaterController!
    /// The version waiting in the menu for the user to look at it.
    private(set) var waitingVersion: String? {
        didSet { if waitingVersion != oldValue { hooks.onChange() } }
    }
    private var restartTimer: Timer?

    /// Nil when this build can't update itself (see `canUpdate`).
    init?(info: [String: Any] = Bundle.main.infoDictionary ?? [:], hooks: Hooks) {
        guard Self.canUpdate(info: info) else { return nil }
        self.hooks = hooks
        super.init()
        controller = SPUStandardUpdaterController(
            startingUpdater: true, updaterDelegate: self, userDriverDelegate: self)
    }

    /// Only release builds know where to look for updates and which key signs
    /// them. `make` leaves the feed out, so a build from source is never
    /// replaced by a release.
    static func canUpdate(info: [String: Any]) -> Bool {
        ["SUFeedURL", "SUPublicEDKey"].allSatisfy { !(info[$0] as? String ?? "").isEmpty }
    }

    var controls: UpdateControls {
        let updater = controller.updater
        return UpdateControls(
            checksAutomatically: { updater.automaticallyChecksForUpdates },
            setChecksAutomatically: { [weak self] on in
                updater.automaticallyChecksForUpdates = on
                if !on { self?.waitingVersion = nil }
            },
            installsAutomatically: { updater.automaticallyDownloadsUpdates },
            setInstallsAutomatically: { updater.automaticallyDownloadsUpdates = $0 },
            lastCheck: { updater.lastUpdateCheckDate },
            checkNow: { [weak self] in self?.checkNow() }
        )
    }

    /// Checks now, or brings the waiting update's window forward.
    func checkNow() {
        controller.checkForUpdates(nil)
    }

    // MARK: - SPUStandardUserDriverDelegate

    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverShouldHandleShowingScheduledUpdate(
        _ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool
    ) -> Bool {
        immediateFocus || !hooks.canRemindInMenuBar()
    }

    func standardUserDriverWillHandleShowingUpdate(
        _ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState
    ) {
        if !handleShowingUpdate { waitingVersion = update.displayVersionString }
    }

    func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) {
        waitingVersion = nil
    }

    func standardUserDriverWillFinishUpdateSession() {
        waitingVersion = nil
    }

    // MARK: - SPUUpdaterDelegate

    /// An automatic update is downloaded and would install when Claudios quits.
    /// Claudios rarely quits, so restart at the first quiet moment instead.
    /// Quitting before then still installs it.
    func updater(
        _ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem,
        immediateInstallationBlock immediateInstallHandler: @escaping () -> Void
    ) -> Bool {
        log("update: \(item.displayVersionString) downloaded, waiting for a quiet moment to restart")
        restartTimer?.invalidate()
        let timer = Timer(timeInterval: 60, repeats: true) { [weak self] _ in
            // The user may have turned updates off since the download.
            guard let self, updater.automaticallyChecksForUpdates, updater.automaticallyDownloadsUpdates,
                  self.hooks.canRestart() else { return }
            immediateInstallHandler()
        }
        timer.tolerance = 10
        RunLoop.main.add(timer, forMode: .common)
        restartTimer = timer
        return true
    }

    func updaterWillRelaunchApplication(_ updater: SPUUpdater) {
        log("update: restarting into the new version")
    }

    func updater(_ updater: SPUUpdater, didAbortWithError error: Error) {
        log("update: \(error.localizedDescription)")
    }

    private func log(_ message: String) {
        FileHandle.standardOutput.write(Data("claudios: \(message)\n".utf8))
    }
}
