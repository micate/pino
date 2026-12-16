import AppKit
import Darwin

enum TaskHost {
    static let qoder = "com.qoder.app"
    static let desktop:[Agent:String] = [
        .codex:"com.openai.codex", .claude:"com.anthropic.claudefordesktop",
        .cursor:"com.todesktop.230313mzl4w4u92", .qoder:qoder,
        .qwenWork:"cn.qwenwork.desktop.mac", .copilot:"com.microsoft.VSCode",
        .antigravity:"com.google.antigravity"
    ]
    private static let supported = Set(desktop.values).union([
        "com.apple.Terminal","com.googlecode.iterm2","com.mitchellh.ghostty",
        "dev.warp.Warp-Stable","com.github.wez.wezterm","org.alacritty","net.kovidgoyal.kitty",
        "com.microsoft.VSCodeInsiders","com.qoder.ide","com.google.antigravity-ide"
    ])

    static func detect() -> String? {
        var pid = getppid()
        for _ in 0..<24 where pid > 1 {
            if let id = NSRunningApplication(processIdentifier:pid)?.bundleIdentifier,
               supported.contains(id) {return id}
            var info = proc_bsdinfo()
            let size = Int32(MemoryLayout<proc_bsdinfo>.size)
            guard proc_pidinfo(pid,PROC_PIDTBSDINFO,0,&info,size) == size else {break}
            pid = pid_t(info.pbi_ppid)
        }
        return nil
    }

    static func cursorLink(_ row:Activity) -> URL? {
        // Grok Build 3.34.23 uses the Hook conversation_id as the composer ID.
        guard row.agent == .cursor, target(row) == desktop[.cursor], Hook.valid(row.thread) else {return nil}
        return URL(string:"cursor://anysphere.cursor-deeplink/agent?id=" + row.thread)
    }

    static func target(_ row:Activity) -> String? {
        if let id = row.hostBundleID, supported.contains(id) {return id}
        return desktop[row.agent]
    }
}
