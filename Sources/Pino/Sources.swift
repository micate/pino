import Foundation

extension Agent {
    var displayName:String {
        switch self {
        case .claude: return "Claude"
        case .cursor: return "Grok Build / Cursor"
        default: return L(rawValue)
        }
    }
    var key:String {
        switch self {
        case .qwenWork: return "qwen-work"
        case .claude: return "claude"
        case .copilot: return "copilot"
        case .custom: return "custom"
        case .codex: return "codex"
        case .cursor: return "cursor"
        case .pi: return "pi"
        case .qoder: return "qoder"
        case .antigravity: return "antigravity"
        case .gemini: return "gemini"
        }
    }
    var bundleID:String? {
        switch self {
        case .claude,.cursor,.antigravity: return TaskHost.desktop[self]
        case .qoder: return "com.qoder.app"
        case .qwenWork: return "cn.qwenwork.desktop.mac"
        default: return nil
        }
    }
    var configPath:String? {
        switch self {
        case .claude: return "~/.claude/settings.json"
        case .cursor: return "~/.cursor/hooks.json"
        case .qoder: return "~/.qoder/settings.json"
        case .qwenWork: return "~/.qwenworkcn/settings.json"
        case .copilot: return "~/.copilot/hooks/pino.json"
        case .pi: return "~/.pi/agent/extensions/pino.ts"
        case .antigravity: return "~/.gemini/config/hooks.json"
        case .gemini: return "~/.gemini/settings.json"
        default: return nil
        }
    }
    var events:[String] {
        switch self {
        case .claude: return ["UserPromptSubmit","PermissionRequest","PostToolUse","Stop","StopFailure","SessionEnd"]
        case .qoder: return ["UserPromptSubmit","PreToolUse","PermissionRequest","PostToolUse","PostToolUseFailure","Stop","SessionEnd"]
        case .qwenWork: return ["UserPromptSubmit","Notification","PostToolUse","PostToolUseFailure","Stop","SessionEnd"]
        case .cursor: return ["beforeSubmitPrompt","stop","sessionEnd"]
        case .copilot: return ["userPromptSubmitted","agentStop","sessionEnd","errorOccurred"]
        case .antigravity: return ["PreInvocation","Stop"]
        case .gemini: return ["BeforeAgent","AfterAgent","SessionEnd"]
        default: return []
        }
    }
    var hint:String {
        switch self {
        case .codex: return L("只读访问本机会话")
        case .claude: return L("Cowork、Chat 只读本地记录 · Code 使用 Hook")
        case .custom: return L("标准输入 · JSON v1")
        case .pi: return L("安装 TypeScript 扩展")
        case .copilot: return L("CLI 和 VS Code 共用 · 运行与完成")
        case .cursor,.antigravity,.gemini: return L("Hook · 运行与完成")
        default: return L("Hook · 运行、待确认与完成")
        }
    }
    var connectionStatus:String {
        guard let path = configPath else {return L("等待事件")}
        let url = URL(fileURLWithPath:(path as NSString).expandingTildeInPath)
        guard FileManager.default.fileExists(atPath:url.path) else {return L("未找到配置")}
        guard let data = try? Data(contentsOf:url) else {return L("配置不可读")}
        if self == .pi {return data.range(of:Data("--event".utf8)) == nil ? L("未检测到 Pino 扩展"):L("等待扩展事件")}
        guard let json = try? JSONSerialization.jsonObject(with:data) as? [String:Any] else {return L("配置格式无法识别")}
        let hooks = json[self == .antigravity ? "pino" : "hooks"] as? [String:Any] ?? [:]
        if self == .antigravity && hooks["enabled"] as? Bool == false {return L("Pino Hook 已停用")}
        let count = events.filter { event in
            let groups = hooks[event] as? [[String:Any]] ?? []
            return groups.contains { group in
                let handlers = group["hooks"] as? [[String:Any]] ?? [group]
                return handlers.contains { item in
                    guard let command = (item["command"] ?? item["bash"]) as? String else {return false}
                    return command.contains("Pino") && (command.contains("--hook \(key) ") ||
                        ((self == .cursor || self == .claude) && command.hasSuffix("--hook")))
                }
            }
        }.count
        if count == 0 {return L("未检测到 Pino Hook")}
        return count == events.count ? L("等待 Hook 事件"):String(format:L("仅配置 %d/%d 个事件"),count,events.count)
    }
}

extension Hook {
    static func config(_ agent:Agent) -> String {
        let path = Bundle.main.executableURL!.path
        let command = "'" + path.replacingOccurrences(of:"'",with:"'\\''") + "'"
        if agent == .custom {
            return #"printf '%s' '{"v":1,"source":"custom","session":"demo","turn":"1","kind":"started","seq":1}' | "# + command + " --event"
        }
        if agent == .pi {
            let quoted = String(decoding:try! JSONEncoder().encode(path),as:UTF8.self)
            return """
            import { spawnSync } from "node:child_process";
            import { randomUUID } from "node:crypto";
            export default function (pi) {
              let turn, outcome, seq = 0;
              function send(ctx, kind) {
                if (!turn) return;
                const input = JSON.stringify({v:1, source:"pi", session:ctx.sessionManager.getSessionId(),
                  title:ctx.sessionManager.getSessionName?.() ?? "",
                  turn, seq:++seq, kind, project:ctx.cwd.split("/").pop()});
                spawnSync(\(quoted), ["--event"], {input, timeout:1500});
              }
              pi.on("agent_start", (_, ctx) => {
                turn ??= randomUUID();
                outcome = undefined;
                send(ctx, "started");
              });
              pi.on("ui_prompt_start", (_, ctx) => send(ctx, "waiting"));
              pi.on("ui_prompt_end", (_, ctx) => send(ctx, "resolved"));
              pi.on("agent_before_settle", e => { outcome = e.outcome; });
              pi.on("agent_settled", (e, ctx) => {
                send(ctx, !e.aborted && outcome === "completed" ? "completed" : "cancelled");
                turn = undefined;
              });
            }
            """
        }
        var hooks = [String:Any]()
        for event in agent.events {
            let cmd = "\(command) --hook \(agent.key) \(event)"
            switch agent {
            case .cursor: hooks[event] = [["command":cmd]]
            case .copilot: hooks[event] = [["type":"command","bash":cmd]]
            case .antigravity: hooks[event] = [["type":"command","command":cmd]]
            default:
                var group:[String:Any] = ["hooks":[["type":"command","command":cmd]]]
                if event == "Notification" {group["matcher"] = "permission_prompt"}
                if agent == .qoder && event == "PreToolUse" {group["matcher"] = "AskUserQuestion"}
                hooks[event] = [group]
            }
        }
        var json:[String:Any] = [agent == .antigravity ? "pino":"hooks":hooks]
        if agent == .cursor || agent == .copilot {json["version"] = 1}
        guard let data = try? JSONSerialization.data(withJSONObject:json,options:[.prettyPrinted,.sortedKeys,.withoutEscapingSlashes]) else {return ""}
        return String(decoding:data,as:UTF8.self)
    }
}
