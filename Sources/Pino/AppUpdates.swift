import AppKit
import Combine
import Sparkle
import SwiftUI
import WebKit

@MainActor
final class AppUpdates: NSObject, SPUUpdaterDelegate, NSMenuItemValidation, ObservableObject {
    let objectWillChange = ObservableObjectPublisher()
    private lazy var controller = SPUStandardUpdaterController(
        startingUpdater: false, updaterDelegate: self, userDriverDelegate: nil)
    private var updater: SPUUpdater { controller.updater }
    private var installNow: (() -> Void)?
    private var updateAvailable = false
    func refreshTitle() {
        menuItem.title = L(updateAvailable ? "立即更新" : "检查更新…")
    }
    let menuItem = NSMenuItem(title: L("检查更新…"), action: #selector(checkOrInstall), keyEquivalent: "")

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
        updateAvailable = true
        refreshTitle()
    }

    func updater(_ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem,
                 immediateInstallationBlock handler: @escaping () -> Void) -> Bool {
        installNow = handler
        updateAvailable = true
        refreshTitle()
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
        updateAvailable = false
        refreshTitle()
    }
}

struct UpdateOptions: View {
    @ObservedObject var updates: AppUpdates
    @State private var showingHistory = false

    var body: some View {
        Toggle(L("每天检查更新"), isOn: $updates.dailyChecks)
        Toggle(L("自动下载并安装更新"), isOn: $updates.automaticInstall)
        Button(L("更新日志")) { showingHistory = true }
            .sheet(isPresented: $showingHistory) {
                VStack(spacing: 0) {
                    HStack {
                        Text(L("更新日志")).font(.headline)
                        Spacer()
                        Button(L("完成")) { showingHistory = false }
                            .keyboardShortcut(.defaultAction)
                    }.padding()
                    Divider()
                    ReleaseHistory()
                }.frame(width: 480, height: 420)
            }
    }
}

private struct ReleaseHistory: NSViewRepresentable {
    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        let view = WKWebView(frame: .zero, configuration: configuration)
        let files = Bundle.main.urls(forResourcesWithExtension: "html", subdirectory: "release-notes") ?? []
        let sections = files.sorted {
            $0.lastPathComponent.compare($1.lastPathComponent, options: .numeric) == .orderedDescending
        }.compactMap { file -> String? in
            guard let notes = try? String(contentsOf: file, encoding: .utf8) else { return nil }
            return "<h2>Pino \(file.deletingPathExtension().lastPathComponent)</h2>\(notes)"
        }
        view.loadHTMLString("""
            <meta name="color-scheme" content="light dark">
            <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'">
            <style>
            body { font: 14px/1.6 -apple-system; margin: 20px 24px; }
            h2 { font-size: 16px; margin: 20px 0 6px; }
            ul { padding-left: 20px; margin: 0; }
            li { margin-bottom: 6px; }
            </style>
            \(sections.isEmpty ? L("暂无更新日志") : sections.joined())
            """, baseURL: nil)
        return view
    }

    func updateNSView(_ view: WKWebView, context: Context) {}
}
