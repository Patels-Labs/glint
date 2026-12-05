import AppKit
import Sparkle

/// Self-updating via Sparkle. Each GitHub release carries an appcast.xml (written by .github/workflows/dmg.yml)
/// listing the new DMG and its EdDSA signature; Info.plist points SUFeedURL at the latest release's copy and holds
/// the public key (SUPublicEDKey) that every update must be signed with.
enum Updates {
    /// Only builds that carry a public key can update; dev builds without one skip Sparkle entirely.
    static let isConfigured = !(Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String ?? "").isEmpty

    private static var controller: SPUStandardUpdaterController?
    private static let reminders = GentleReminders()

    static func start() {
        guard isConfigured, controller == nil else { return }
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: reminders)
        // `Glint --check-for-updates`: check right away, quietly (for testing the release pipeline end to end).
        if CommandLine.arguments.contains("--check-for-updates") { controller?.updater.checkForUpdatesInBackground() }
    }

    static func checkNow() {
        NSApp.activate()
        controller?.updater.checkForUpdates()
    }

    static var automaticallyChecks: Bool {
        get { controller?.updater.automaticallyChecksForUpdates ?? false }
        set { controller?.updater.automaticallyChecksForUpdates = newValue }
    }
}

/// Glint lives in the menu bar with no Dock icon, so a scheduled "update available" window could open behind other
/// apps and go unnoticed. Bring it forward when Sparkle shows it.
private final class GentleReminders: NSObject, SPUStandardUserDriverDelegate {
    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        if handleShowingUpdate && !state.userInitiated { NSApp.activate() }
    }
}
