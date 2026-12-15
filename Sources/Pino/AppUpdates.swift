import AppKit
import Combine
import Combine
import Sparkle
import SwiftUI

@MainActor
final class AppUpdates: NSObject, SPUUpdaterDelegate, NSMenuItemValidation, ObservableObject {
    let objectWillChange = ObservableObjectPublisher()
    private lazy var controller = SPUStandardUpdaterController(
        startingUpdater: false, updaterDelegate: self, userDriverDelegate: nil)
    private var updater: SPUUpdater { controller.updater }
    private var installNow: (() -> Void)?
    let menuItem = NSMenuItem(title: "检查更新…", action: #selector(checkOrInstall), keyEquivalent: "")

    func start() {
        menuItem.target = self
        controller.startUpdater()
    }

    var dailyChecks: Bool {
        get { updater.automaticallyChecksForUpdates }
        set {
            objectWillChange.send()
            if !newValue { updater.automaticallyDownloadsUpdates = false }
            updater.automaticallyChecksForUpdates = newValue
        }
    }

    var automaticInstall: Bool {
        get { updater.automaticallyDownloadsUpdates }
        set {
            objectWillChange.send()
            if newValue { updater.automaticallyChecksForUpdates = true }
            updater.automaticallyDownloadsUpdates = newValue
        }
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        installNow != nil || updater.canCheckForUpdates
    }

    @objc private func checkOrInstall() {
        if let installNow { installNow() }
        else { updater.checkForUpdates() }
    }

    func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        menuItem.title = "立即更新"
    }

    func updater(_ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem,
                 immediateInstallationBlock handler: @escaping () -> Void) -> Bool {
        installNow = handler
        menuItem.title = "立即更新"
        return true
    }

    func updater(_ updater: SPUUpdater, userDidMake choice: SPUUserUpdateChoice,
                 forUpdate item: SUAppcastItem, state: SPUUserUpdateState) {
        if choice == .skip { reset() }
    }

    func updaterDidNotFindUpdate(_ updater: SPUUpdater, error: Error) { reset() }
    func updater(_ updater: SPUUpdater, didAbortWithError error: Error) { reset() }

    private func reset() {
        installNow = nil
        menuItem.title = "检查更新…"
    }
}

struct UpdateOptions: View {
    @ObservedObject var updates: AppUpdates

    var body: some View {
        Toggle("每天检查更新", isOn: $updates.dailyChecks)
        Toggle("自动下载并安装更新", isOn: $updates.automaticInstall)
    }
}
