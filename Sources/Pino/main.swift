import AppKit
import Sparkle
import Carbon.HIToolbox
import SwiftUI

final class NotchPanel:NSPanel {
    override func constrainFrameRect(_ frameRect:NSRect, to screen:NSScreen?) -> NSRect {
        frameRect
    }
    var onHover: (Bool)->Void = {_ in}
    var onSettings: ()->Void = {}
    override func sendEvent(_ event:NSEvent) {
        switch event.type {
        case .mouseEntered: onHover(true)
        case .mouseExited:
            if !frame.contains(NSEvent.mouseLocation) {onHover(false)}
        case .rightMouseDown where event.locationInWindow.y >= frame.height - max(26,screen?.safeAreaInsets.top ?? 0):
            onSettings();return
        default:break
        }
        super.sendEvent(event)
    }
}

final class Application:NSObject, NSApplicationDelegate, NSWindowDelegate {
    private lazy var updates = SPUStandardUpdaterController(
        startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)

    @objc private func toggleChecks(_ sender: NSMenuItem) {
        let updater = updates.updater
        updater.automaticallyChecksForUpdates.toggle()
        sender.state = updater.automaticallyChecksForUpdates ? .on : .off
        if !updater.automaticallyChecksForUpdates {
            updater.automaticallyDownloadsUpdates = false
            downloads.state = .off
        }
    }

    private let checks = NSMenuItem(title: "每天检查更新", action: #selector(toggleChecks), keyEquivalent: "")
    private let downloads = NSMenuItem(title: "自动下载并安装更新", action: #selector(toggleDownloads), keyEquivalent: "")

    @objc private func toggleDownloads(_ sender: NSMenuItem) {
        let updater = updates.updater
        if !updater.automaticallyChecksForUpdates { toggleChecks(checks) }
        updater.automaticallyDownloadsUpdates.toggle()
        sender.state = updater.automaticallyDownloadsUpdates ? .on : .off
    }
    let store = Store()
    let panel = NotchPanel(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
    var host:NSHostingView<Island>?
    private var trimPanel: DispatchWorkItem?
    var preferences:NSWindow?
    var guide:NSWindow?
    var item:NSStatusItem!
    var collapse:DispatchWorkItem?
    var timer:Timer?
    var outside:Any?
    private var settingsKey: EventHotKeyRef?
    private static let settingsID = EventHotKeyID(signature: 0x50696E6F, id: 1) // Pino

    // The nonactivating panel leaves keyboard focus in the foreground app.
    private func updateSettingsKey(_ enabled: Bool) {
        if enabled && settingsKey == nil {
            RegisterEventHotKey(UInt32(kVK_ANSI_Comma), UInt32(cmdKey), Self.settingsID,
                                GetApplicationEventTarget(), 0, &settingsKey)
        } else if !enabled, let key = settingsKey {
            UnregisterEventHotKey(key)
            settingsKey = nil
        }
    }

    private func menuIcon() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            NSColor.black.setFill()
            NSBezierPath(ovalIn: NSRect(x: 0, y: 7, width: 4, height: 4)).fill()
            NSBezierPath(roundedRect: NSRect(x: 7, y: 4, width: 4, height: 10),
                         xRadius: 2, yRadius: 2).fill()
            NSBezierPath(ovalIn: NSRect(x: 14, y: 7, width: 4, height: 4)).fill()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Pino"
        return image
    }

    func applicationDidFinishLaunching(_ notification:Notification) {
        var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            var key = EventHotKeyID()
            guard let context,
                  GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                    nil, MemoryLayout<EventHotKeyID>.size, nil, &key) == noErr,
                  key.signature == Application.settingsID.signature, key.id == Application.settingsID.id
            else { return OSStatus(eventNotHandledErr) }
            let app = Unmanaged<Application>.fromOpaque(context).takeUnretainedValue()
            if app.settingsKey != nil { app.settings() }
            return noErr
        }, 1, &pressed, Unmanaged.passUnretained(self).toOpaque(), nil)
        item = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        item.button?.image = menuIcon()
        let menu = NSMenu()
        func add(_ name:String,_ action:Selector,_ key:String = "") {
            menu.addItem(withTitle:name,action:action,keyEquivalent:key).target = self
        }
        add("显示任务",#selector(showTasks))
        add("设置…",#selector(settings),",")
        menu.addItem(.separator())
        add("关于 Pino",#selector(about))
        if Bundle.main.bundleURL.pathExtension == "app" {
            menu.addItem(withTitle: "检查更新…", action: #selector(SPUStandardUpdaterController.checkForUpdates(_:)), keyEquivalent: "").target = updates
            checks.state = updates.updater.automaticallyChecksForUpdates ? .on : .off
            downloads.state = updates.updater.automaticallyDownloadsUpdates ? .on : .off
            for option in [checks, downloads] {
                option.target = self
                menu.addItem(option)
            }
            menu.addItem(.separator())
        }
        add("退出 Pino",#selector(quit),"q")
        item.menu = menu

        panel.level = .init(rawValue:NSWindow.Level.statusBar.rawValue+1)
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.acceptsMouseMovedEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.stationary,.ignoresCycle]
        panel.onSettings = {[weak self] in self?.settings()}
        panel.onHover = {[weak self] inside in
            guard let self else {return}
            self.collapse?.cancel()
            if inside {
                if self.store.hover && !self.store.expanded && self.guide?.isVisible != true {self.showTasks()}
                self.updateSettingsKey(self.store.expanded)
            } else {
                self.updateSettingsKey(false)
                let work = DispatchWorkItem { [weak self] in self?.hideTasks() }
                self.collapse = work
                DispatchQueue.main.asyncAfter(deadline:.now()+0.24,execute:work)
            }
        }
        store.changed = {[weak self] in self?.render()}
        NotificationCenter.default.addObserver(self,selector:#selector(render),name:NSApplication.didChangeScreenParametersNotification,object:nil)
        outside = NSEvent.addGlobalMonitorForEvents(matching:[.leftMouseDown,.rightMouseDown]) { [weak self] _ in self?.hideTasks() }
        if store.ready {render();store.refresh()} else {welcome()}
        timer = Timer.scheduledTimer(withTimeInterval:2,repeats:true){[weak self] _ in self?.store.refresh()}
        timer?.tolerance = 0.4
    }

    @objc func render(){
        guard store.ready,let screen = NSScreen.screens.first(where:{$0.safeAreaInsets.top>0}) ?? NSScreen.screens.first else {return}
        let frame = screen.frame
        var center = frame.midX
        var gap:CGFloat = store.rows.isEmpty ? 72:54
        if let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea, right.minX > left.maxX {
            center = (left.maxX+right.minX)/2
            gap = right.minX-left.maxX
        }
        let bar = screen.safeAreaInsets.top > 0 ? screen.safeAreaInsets.top : max(26,NSStatusBar.system.thickness)
        let g = Geometry.make(gap:gap,bar:bar,rows:store.rows,open:store.expanded,maxHeight:min(490,frame.height-110))
        let rect = NSRect(x:center-gap/2-g.left,y:frame.maxY-g.height,width:g.width,height:g.height)
        trimPanel?.cancel()
        let animate = store.motion && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            && panel.isVisible && panel.frame.maxY == rect.maxY && panel.frame.intersects(rect)
        // Keep enough drawing space for outgoing badges and the collapsing list.
        let canvas = animate ? panel.frame.union(rect) : rect
        func island(in bounds:NSRect) -> Island {
            Island(store:store,layout:g,expanded:store.expanded,anchorX:center-bounds.minX,
                   animate:animate,onSettings:panel.onSettings)
        }
        let view = island(in:canvas)
        if let host {
            if animate && canvas != panel.frame {
                // Settle the old layout at the top of the larger window before animating.
                host.rootView.anchorX = view.anchorX
                panel.setFrame(canvas,display:false)
                host.layoutSubtreeIfNeeded()
            }
            host.rootView = view
        }
        else {
            let content = NSHostingView(rootView:view)
            content.sizingOptions = []
            content.addTrackingArea(NSTrackingArea(rect:.zero,options:[.activeAlways,.mouseEnteredAndExited,.inVisibleRect],owner:panel,userInfo:nil))
            panel.contentView = content
            host = content
        }
        panel.setFrame(canvas,display:true)
        if canvas != rect {
            let work = DispatchWorkItem { [weak self] in
                guard let self else {return}
                self.host?.rootView.anchorX = center-rect.minX
                self.panel.setFrame(rect,display:true)
            }
            trimPanel = work
            DispatchQueue.main.asyncAfter(deadline:.now()+view.duration+0.04,execute:work)
        }
        updateSettingsKey(store.expanded && rect.contains(NSEvent.mouseLocation))
        if !panel.isVisible {panel.orderFrontRegardless()}
    }

    @objc func showTasks(){
        guard store.ready else {welcome();return}
        store.expanded = true
        render()
    }
    func hideTasks(){
        guard store.expanded else {return}
        store.expanded = false
        render()
    }
    @objc func about(){
        hideTasks()
        NSApp.activate(ignoringOtherApps:true)
        NSApp.orderFrontStandardAboutPanel(nil)
    }
    @objc func quit(){NSApp.terminate(nil)}
    func window(_ title:String,_ controller:NSViewController) -> NSWindow {
        let win = NSWindow(contentViewController:controller)
        win.title = title
        win.styleMask = [.titled,.closable,.miniaturizable]
        win.isReleasedWhenClosed = false
        win.delegate = self
        win.center()
        return win
    }
    func present(_ window:NSWindow?) {
        hideTasks()
        NSApp.activate(ignoringOtherApps:true)
        window?.makeKeyAndOrderFront(nil)
    }
    @objc func settings(){
        guard store.ready else {welcome();return}
        guide?.close()
        if preferences == nil {
            let tabs = NSTabViewController()
            tabs.tabStyle = .toolbar
            tabs.canPropagateSelectedChildViewControllerTitle = false
            for page in Preferences.Page.allCases {
                let view = Preferences(store:store,page:page).onExitCommand{[weak self] in self?.preferences?.close()}
                let item = NSTabViewItem(viewController:NSHostingController(rootView:view))
                item.label = page.rawValue
                item.image = NSImage(systemSymbolName:page == .general ? "gearshape" : "cpu",accessibilityDescription:page.rawValue)
                tabs.addTabViewItem(item)
            }
            let win = window("设置",tabs)
            win.toolbarStyle = .preference
            win.setContentSize(NSSize(width:540,height:460))
            win.center()
            preferences = win
        }
        present(preferences)
    }
    private func welcome(){
        if guide == nil {
            guide = window("Pino",NSHostingController(rootView:Welcome(selection:store.enabled){ [weak self] selection in
                guard let self else {return}
                self.store.begin(selection)
                self.guide?.close()
                self.render()
            }))
            guide?.titleVisibility = .hidden
            guide?.styleMask.insert(.fullSizeContentView)
        }
        present(guide)
    }
    func windowWillClose(_ notification:Notification) {
        if let win = notification.object as? NSWindow, win === guide {guide = nil}
    }
    func applicationShouldHandleReopen(_ sender:NSApplication, hasVisibleWindows flag:Bool)->Bool {
        settings()
        return true
    }
}

let args = Array(CommandLine.arguments.dropFirst())
if args.first == "--install" || args.first == "--uninstall" {
    guard args.count == 2, let agent = Agent.allCases.first(where:{$0.key == args[1] && $0.configPath != nil}) else {exit(2)}
    do {
        let install = args.first == "--install"
        let local = agent == .qwenWork && QwenSessions.available
        if !local || !install {try Installer(agent).apply(install:install)}
        if local && install {_ = try QwenSessions.read()}
        let prefs = UserDefaults.standard
        var enabled = Set(prefs.stringArray(forKey:"agents") ?? ["Codex"])
        if install {enabled.insert(agent.rawValue)} else {enabled.remove(agent.rawValue)}
        prefs.set(Array(enabled),forKey:"agents")
        print(agent.rawValue,install ? "已接入":"已卸载",local ? "只读模式":agent.connectionStatus)
        exit(0)
    } catch {
        print(error.localizedDescription)
        exit(1)
    }
}
if args.first == "--hook" || args.first == "--event" {
    var input = Data()
    while input.count <= 4_194_304, let chunk = try? FileHandle.standardInput.read(upToCount:65536), !chunk.isEmpty {
        input.append(chunk)
    }
    if args.count == 1 || args.count == 3 {
        try? Hook.receive(input,source:args.count == 3 ? args[1]:nil,name:args.count == 3 ? args[2]:nil,generic:args.first == "--event")
    }
    print("{}")
    exit(0)
}
if args.first == "--config" {
    guard args.count == 2, let agent = Agent.allCases.first(where:{$0.key == args[1] && $0 != .codex}) else {exit(2)}
    print(Hook.config(agent))
    exit(0)
}
if args.first == "--check-agents" {
    let snapshot = Monitor().scan(Set(Agent.allCases.filter{$0 != .codex}))
    for agent in Agent.allCases where agent != .codex {
        let rows = snapshot.rows.filter{$0.agent == agent}
        print(agent.rawValue,snapshot.status[agent] ?? agent.connectionStatus,"·",rows.count,"条有效记录",rows.max(by:{$0.date < $1.date})?.phase.rawValue ?? "")
    }
    exit(0)
}
if CommandLine.arguments.contains("--check") {
    let snapshot = Monitor().scan([.codex])
    print(snapshot.status[.codex] ?? "无连接")
    for phase in Phase.allCases {print(phase == .done ? "尚未确认已读的完成记录" : phase.rawValue,snapshot.rows.filter{$0.phase == phase}.count)}
    exit(snapshot.status[.codex]?.hasPrefix("已连接") == true ? 0:1)
}
let app = NSApplication.shared
let delegate = Application()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
