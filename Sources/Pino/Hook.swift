import Foundation
import Darwin

enum Hook {
    static var directory: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Pino/Events")
    }
    static func read(_ agents:Set<Agent>, at dir:URL = directory) -> [Agent:[Activity]] {
        guard !agents.isEmpty else {return [:]}
        let files = (try? FileManager.default.contentsOfDirectory(at:dir,includingPropertiesForKeys:nil)) ?? []
        var result = [Agent:[Activity]]()
        for url in files where url.pathExtension == "json" {
            guard let agent = agents.first(where:{url.lastPathComponent.hasPrefix($0.rawValue+"-")}),
                  let data = try? Data(contentsOf:url),
                  let row = try? JSONDecoder().decode(Activity.self,from:data),
                  row.agent == agent, row.date.timeIntervalSinceNow > (row.phase == .done ? -604800 : -21600) else {continue}
            result[agent,default:[]].append(row)
        }
        return result
    }

    enum Kind:String {case started, progress, waiting, resolved, completed, failed, cancelled, closed}
    static func valid(_ id:String) -> Bool {
        id.range(of:"\\A[a-zA-Z0-9_-]{1,128}\\z",options:.regularExpression) != nil
    }
    static func receive(_ data:Data, source:String? = nil, name:String? = nil,
                        generic:Bool = false, at dir:URL = directory) throws {
        guard data.count <= 4_194_304,
              let e = try JSONSerialization.jsonObject(with:data) as? [String:Any],
              e["parent"] == nil, e["parent_session_id"] == nil, e["agent_id"] == nil,
              e["agentId"] == nil else {return}
        let agent:Agent, id:String, kind:Kind
        var turn:String?, seq:Int?, request:String?
        if generic {
            guard e["v"] as? Int == 1,
                  let a = [Agent.custom,.pi].first(where:{$0.key == e["source"] as? String}),
                  let session = e["session"] as? String, let t = e["turn"] as? String, valid(t),
                  let n = e["seq"] as? Int, n > 0,
                  let k = Kind(rawValue:e["kind"] as? String ?? "") else {return}
            agent = a; id = session; kind = k; turn = t; seq = n
            request = e["request"] as? String
            if let request, !valid(request) {return}
        } else {
            let payloadName = (e["hook_event_name"] ?? e["hookEventName"]) as? String
            if let source {
                guard let a = Agent.allCases.first(where:{$0.key == source}) else {return}
                agent = a
            } else {
                agent = e["conversation_id"] != nil ? .cursor : .claude
            }
            let aliases = ["UserPromptSubmit":"userPromptSubmitted","Stop":"agentStop",
                           "SessionEnd":"sessionEnd","ErrorOccurred":"errorOccurred"]
            let normalized = payloadName.map { agent == .copilot ? aliases[$0] ?? $0 : $0 }
            guard let event = name ?? normalized, normalized == nil || normalized == event else {return}
            guard agent.events.contains(event),
                  let session = (agent == .cursor ? e["conversation_id"] : agent == .antigravity ? e["conversationId"] : (e["session_id"] ?? e["sessionId"])) as? String else {return}
            if let root = e["rootConversationId"] as? String, !root.isEmpty, root != session {return}
            id = session
            if agent == .qoder {
                let tool = (e["tool_name"] ?? e["toolName"]) as? String
                if tool == "AskUserQuestion" {request = tool}
            }
            if agent == .cursor || agent == .antigravity {
                let parent = agent == .cursor ? "parent_tool_call_id" : "parentConversationId"
                if let value = e[parent] as? String, !value.isEmpty {return}
                let key = agent == .cursor ? "generation_id" : "executionId"
                if let value = e[key] as? String, valid(value) {turn = value}
            }
            switch event {
            case "UserPromptSubmit","beforeSubmitPrompt","userPromptSubmitted","PreInvocation","BeforeAgent": kind = .started
            case "PostToolUse","PostToolUseFailure": kind = .resolved
            case "PermissionRequest": kind = .waiting
            case "PreToolUse" where request == "AskUserQuestion": kind = .waiting
            case "Notification" where e["notification_type"] as? String == "permission_prompt": kind = .waiting
            case "Stop" where agent == .antigravity:
                let reason = e["terminationReason"] as? String ?? ""
                if !["NO_TOOL_CALL","TERMINAL_STEP_TYPE"].contains(reason) ||
                    !(e["error"] as? String ?? "").isEmpty {kind = .failed}
                else if e["fullyIdle"] as? Bool == true {kind = .completed}
                else {return}
            case "Stop","agentStop","AfterAgent":
                let status = e["status"] as? String ?? "completed"
                let reason = (e["stopReason"] ?? e["stop_reason"]) as? String
                let successful = agent != .copilot || reason == nil || reason == "end_turn"
                kind = successful && status == "completed" && e["error"] == nil && e["aborted"] as? Bool != true ? .completed : .failed
            case "stop": kind = e["status"] as? String == "completed" ? .completed : .cancelled
            case "StopFailure","errorOccurred": kind = .failed
            case "SessionEnd","sessionEnd": kind = .closed
            default: return
            }
        }
        guard valid(id) else {return}
        let roots = e[agent == .antigravity ? "workspacePaths" : "workspace_roots"] as? [String]
        let cwd = [e["cwd"] as? String,e["project"] as? String,roots?.first]
            .compactMap { $0 }.first { !$0.isEmpty } ?? ""
        let project = String((cwd as NSString).lastPathComponent.prefix(120))
        let fm = FileManager.default
        try fm.createDirectory(at:dir,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        let lock = open(dir.appendingPathComponent(".lock").path,O_CREAT | O_RDWR | O_NOFOLLOW,0o600)
        guard lock >= 0 else {return}
        defer {close(lock)}
        guard flock(lock,LOCK_EX) == 0 else {return}
        let path = dir.appendingPathComponent(agent.rawValue + "-" + id + ".json")
        let old = try? JSONDecoder().decode(Activity.self,from:Data(contentsOf:path))
        if agent == .cursor && kind == .started && turn != nil && old?.turn == turn {return}
        if kind != .started, let turn, let previous = old?.turn, turn != previous {return}
        if generic {
            if kind != .started && old == nil {return}
            if old?.turn == turn && (old?.sequence ?? 0) >= (seq ?? 0) {return}
            if old?.phase == .done && old?.turn == turn {return}
        }
        if kind == .completed && old?.phase == .done {return}
        if kind == .completed && old == nil && agent != .cursor && agent != .claude {return}
        var pending = kind == .started ? Set<String>() : old?.requests ?? []
        switch kind {
        case .closed,.failed,.cancelled:
            if let old, old.phase != .done {try fm.removeItem(at:path)}
            return
        case .waiting: pending.insert(request ?? "default")
        case .resolved: pending.remove(request ?? "default")
        case .completed: pending.removeAll()
        default: break
        }
        let phase:Phase = kind == .completed ? .done : pending.isEmpty ? .running : .waiting
        let title = agent == .pi ? Activity.displayTitle(e["title"] as? String) : nil
        let row = Activity(agent:agent,thread:id,title:title ?? (agent.displayName+" · "+String(id.prefix(8))),
                           project:project.isEmpty ? old?.project ?? "" : project,phase:phase,date:Date(),
                           turn:turn ?? (kind == .started ? nil : old?.turn),sequence:seq,requests:pending,
                           hostBundleID:TaskHost.detect() ?? (kind == .started ? nil : old?.hostBundleID))
        try JSONEncoder().encode(row).write(to:path,options:.atomic)
        try fm.setAttributes([.posixPermissions:0o600],ofItemAtPath:path.path)
    }
}
