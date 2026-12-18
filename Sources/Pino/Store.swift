import SwiftUI

final class Store: ObservableObject {
    @Published var rows = [Activity]()
    private var badgeRows = [Activity]()
    var panelRows:[Activity] {expanded ? rows : badgeRows}
    @Published var status = [Agent:String]()
    @Published var expanded = false
    @Published var enabled: Set<Agent> {
        didSet {
            defaults.set(enabled.map(\.rawValue),forKey:"agents")
            rows.removeAll { !enabled.contains($0.agent) }
            badgeRows.removeAll { !enabled.contains($0.agent) }
            changed()
            refresh()
        }
    }
    @Published var hover:Bool {didSet {defaults.set(hover,forKey:"hover")}}
    @Published var motion:Bool {didSet {defaults.set(motion,forKey:"motion")}}
    @Published var privacy:Bool {didSet {defaults.set(privacy,forKey:"privacy")}}
    private let defaults = UserDefaults.standard
    private var read:Set<String>
    private let monitor = Monitor()
    private var claudeSessions = [String:ClaudeSessions.Match]()
    private let worker = DispatchQueue(label:"dev.micate.Pino.scan",qos:.utility)
    private var busy = false
    var changed:()->Void = {}
    var ready:Bool {defaults.bool(forKey:"ready")}
    init() {
        let d = UserDefaults.standard
        d.register(defaults:["agents":["Codex"],"hover":true,"motion":true])
        enabled = Set((d.stringArray(forKey:"agents") ?? []).compactMap(Agent.init))
        read = Set(d.stringArray(forKey:"read") ?? [])
        hover = d.bool(forKey:"hover")
        motion = d.bool(forKey:"motion")
        privacy = d.bool(forKey:"privacy")
    }
    func begin(_ selected:Set<Agent>) {
        defaults.set(true,forKey:"ready")
        enabled = selected
    }
    func refresh() {
        guard ready, !busy else {return}
        busy = true
        let sources = enabled
        let scanner = monitor
        worker.async { [weak self] in
            let snapshot = scanner.scan(sources)
            DispatchQueue.main.async { [weak self] in
                guard let self else {return}
                self.busy = false
                guard sources == self.enabled else {self.refresh();return}
                self.apply(snapshot)
            }
        }
    }
    private func apply(_ snapshot:Snapshot) {
        claudeSessions = snapshot.claudeSessions
        if status != snapshot.status {status = snapshot.status}
        for agent in enabled where defaults.object(forKey:"since."+agent.rawValue) == nil {
            defaults.set(Date(),forKey:"since."+agent.rawValue)
        }
        var visible = [Activity]()
        for row in snapshot.rows.sorted(by:{$0.date > $1.date}) {
            let key = "since."+row.agent.rawValue
            if row.phase == .done {
                guard row.date > (defaults.object(forKey:key) as? Date ?? Date()), !read.contains(row.stamp) else {continue}
            }
            visible.append(row)
        }
        let now = Date()
        let badges = visible.filter { $0.showsBadge(at:now) }
        if visible != rows || badges != badgeRows {
            badgeRows = badges
            rows = visible
            changed()
        }
    }
    func mark(_ items:[Activity]) {
        for row in items where row.phase == .done {read.insert(row.stamp)}
        defaults.set(Array(read),forKey:"read")
        rows.removeAll { $0.phase == .done && read.contains($0.stamp) }
        badgeRows.removeAll { $0.phase == .done && read.contains($0.stamp) }
        changed()
    }
    func title(_ row:Activity) -> String {
        privacy ? row.sourceLabel+" · "+row.thread.suffix(6) : row.title
    }
    func open(_ row:Activity) {
        let claudeLink = row.claudeDesktopLink ?? claudeSessions[row.thread]?.link(for:row)
        if let url = claudeLink ?? TaskHost.cursorLink(row) ?? ReadReceipts.qoderLink(row),
           let bundle = TaskHost.desktop[row.agent],
           let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier:bundle) {
            NSWorkspace.shared.open([url],withApplicationAt:app,configuration:.init()) { [weak self] _,error in
                DispatchQueue.main.async {
                    guard let self else {return}
                    if error != nil {self.activateHost(row); return}
                    // Launch Services cannot confirm navigation. Only Qoder supplies a read receipt.
                    self.expanded = false
                    self.changed()
                }
            }
            return
        }
        if let url = row.link, NSWorkspace.shared.open(url) {
            mark([row])
            expanded = false
            changed()
            return
        }
        activateHost(row)
    }
    private func activateHost(_ row:Activity) {
        guard let id = TaskHost.target(row),
              let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier:id) else {
            showCopyDialog(row)
            return
        }
        // Reopen the app so macOS can restore a minimized window as well.
        NSWorkspace.shared.openApplication(at:app,configuration:.init()) { [weak self] app,error in
            DispatchQueue.main.async {
                guard let self else {return}
                guard let app, error == nil else {self.showCopyDialog(row); return}
                self.expanded = false
                self.changed()
                if row.agent == .antigravity {AntigravityNavigation.select(row.thread,in:app)}
            }
        }
    }
    func copySession(_ row:Activity, resume:Bool = false) {
        let command = resume && row.isClaudeCode && Hook.valid(row.thread) ? "claude --resume " : ""
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(command+row.thread,forType:.string)
    }
    private func showCopyDialog(_ row:Activity) {
        let alert = NSAlert()
        alert.messageText = row.agent.displayName
        alert.informativeText = row.isClaudeCode ? L("在对应项目终端中执行恢复命令。") : L("无法直接定位此会话，可复制会话 ID。")
        alert.addButton(withTitle:row.isClaudeCode ? L("复制恢复命令") : L("复制会话 ID"))
        alert.addButton(withTitle:L("取消"))
        NSApp.activate(ignoringOtherApps:true)
        if alert.runModal() == .alertFirstButtonReturn {
            copySession(row,resume:row.isClaudeCode)
        }
    }
}
