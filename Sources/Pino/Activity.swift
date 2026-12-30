import Foundation
import SQLite3

enum Agent: String, CaseIterable, Codable {
    case codex = "Codex", claude = "Claude Code", cursor = "Cursor"
    case qoder = "Qoder", qwenWork = "千问办公", copilot = "GitHub Copilot"
    case pi = "Pi", custom = "自定义"
    case antigravity = "Antigravity", gemini = "Gemini CLI"
    var symbol: String {
        switch self {
        case .codex: return "terminal.fill"
        case .claude: return "asterisk"
        case .cursor: return "cube.fill"
        case .qoder: return "q.circle.fill"
        case .qwenWork: return "doc.text.fill"
        case .copilot: return "eyeglasses"
        case .pi: return "p.circle.fill"
        case .custom: return "terminal.fill"
        case .antigravity: return "arrow.up.circle.fill"
        case .gemini: return "sparkles"
        }
    }
}

enum Phase: String, Codable, CaseIterable {
    case waiting = "待确认", running = "运行中", done = "已完成 · 未读"
}

struct Activity: Identifiable, Codable, Equatable {
    static func displayTitle(_ raw:String?) -> String? {
        raw?.trimmingCharacters(in:.whitespacesAndNewlines)
            .split(whereSeparator: \.isNewline).first.map { String($0.prefix(100)) }
    }

    let agent: Agent
    let thread: String
    var title: String
    var project: String
    var phase: Phase
    var date: Date
    var turn: String?
    var sequence: Int?
    var requests: Set<String>?
    var hostBundleID: String?
    var claudeMode:ClaudeMode?
    var id: String {
        if agent == .claude && !isClaudeCode {return sourceLabel + ":" + thread}
        return agent.rawValue + ":" + thread
    }
    var stamp: String { id + ":" + (turn.map { "turn:" + $0 } ?? String(Int64(date.timeIntervalSince1970*1000))) }
    var link: URL? {
        guard agent == .codex, UUID(uuidString: thread) != nil else { return nil }
        return URL(string:"codex://threads/" + thread)
    }
}

struct Turn {
    var completedID: String?
    var phase: Phase?
    var date = Date.distantPast
    private var syncCalls = Set<String>()
    private var asyncQuestions = [String:Set<Int>]() // Call ID → unanswered question indices
    private var waiting: Bool { !syncCalls.isEmpty || !asyncQuestions.isEmpty }
    mutating func consume(_ line: Data.SubSequence) {
        // JSON key order varies. Long arguments can precede the event type.
        guard line.range(of:Self.eventMarker) != nil || line.range(of:Self.callMarker) != nil ||
              (!asyncQuestions.isEmpty && line.range(of:Self.messageMarker) != nil) else { return }
        guard let json = try? JSONSerialization.jsonObject(with:Data(line)) as? [String:Any],
              let p = json["payload"] as? [String:Any], let type = p["type"] as? String,
              let iso = json["timestamp"] as? String,
              let time = (try? Date(iso, strategy:.iso8601.precisionFraction)) ?? (try? Date(iso,strategy:.iso8601)) else { return }
        if json["type"] as? String == "event_msg" {
            switch type {
            case "task_started": phase = .running
            case "task_complete": phase = .done
            case "turn_aborted","task_failed": phase = nil
            default: return
            }
            syncCalls.removeAll()
            asyncQuestions.removeAll()
            completedID = phase == .done ? p["turn_id"] as? String : nil
        } else {
            let wasWaiting = waiting
            consumeInput(type, p)
            guard waiting != wasWaiting else { return }
            phase = waiting ? .waiting : .running
        }
        date = time
    }

    private static let eventMarker = Data("event_msg".utf8)
    private static let callMarker = Data("function_call".utf8)
    private static let messageMarker = Data("message".utf8)

    private mutating func consumeInput(_ type:String, _ payload:[String:Any]) {
        if type == "message", payload["role"] as? String == "user",
           let content = payload["content"] as? [[String:Any]] {
            for part in content where part["type"] as? String == "input_text" {
                if let text = part["text"] as? String { consumeReplies(text) }
            }
            return
        }
        guard let id = payload["call_id"] as? String else { return }
        if type == "function_call_output" {
            syncCalls.remove(id)
            // Async output acknowledges delivery. Only a user reply answers the question.
            if asyncQuestions[id] != nil, let output = payload["output"] as? String,
               let result = try? JSONSerialization.jsonObject(with:Data(output.utf8)) as? [String:Any],
               result["accepted"] as? Bool == false {
                asyncQuestions[id] = nil
            }
        } else if type == "function_call" {
            switch payload["name"] as? String {
            case "request_user_input": syncCalls.insert(id)
            case "request_user_input_async":
                let arguments = payload["arguments"] as? String ?? ""
                let args = try? JSONSerialization.jsonObject(with:Data(arguments.utf8)) as? [String:Any]
                let questions = args?["questions"] as? [Any]
                asyncQuestions[id] = Set(0..<(questions?.count ?? 1))
            default: break
            }
        }
    }

    private mutating func consumeReplies(_ text:String) {
        let start = "<send_user_message_question_reply>", end = "</send_user_message_question_reply>"
        let message = text.trimmingCharacters(in:.whitespacesAndNewlines)
        guard message.hasPrefix(start), message.hasSuffix(end),
              let replies = try? JSONSerialization.jsonObject(with:Data(message.dropFirst(start.count).dropLast(end.count).utf8)) as? [[String:Any]] else { return }
        for reply in replies {
            guard let key = reply["questionItemId"] as? String,
                  let parts = try? JSONSerialization.jsonObject(with:Data(key.utf8)) as? [Any],
                  parts.count == 3, parts[0] as? String == "request_user_input_async",
                  let id = parts[1] as? String, let index = parts[2] as? Int else { continue }
            asyncQuestions[id]?.remove(index)
            if asyncQuestions[id]?.isEmpty == true { asyncQuestions[id] = nil }
        }
    }
}

private extension Date.ISO8601FormatStyle {
    var precisionFraction: Self { Self(includingFractionalSeconds:true) }
}

// Keep only the lifecycle state and the offset of the last full JSONL record.
struct LogCursor {
    var offset: UInt64 = 0
    var turn = Turn()
    mutating func update(_ path:String) throws {
        let file = try FileHandle(forReadingFrom:URL(fileURLWithPath:path))
        defer { try? file.close() }
        let end = try file.seekToEnd()
        if end < offset { self = LogCursor() }
        guard end != offset else { return }
        if offset == 0 {
            // Find the most recent lifecycle event without loading an entire long conversation.
            var pos = end
            var carry = Data()
            while pos > 0 {
                let count = min(pos,65536)
                pos -= count
                try file.seek(toOffset:pos)
                let data = try file.read(upToCount:Int(count)) ?? Data()
                let parts = (data + carry).split(separator:10,omittingEmptySubsequences:false)
                carry = pos > 0 ? Data(parts[0]) : Data()
                // A writer can be in the middle of appending the final event.
                let complete = pos + count == end ? parts.dropLast() : parts[...]
                for line in complete.dropFirst(pos > 0 ? 1 : 0).reversed() {
                    let head = String(decoding:line.prefix(200),as:UTF8.self)
                    if head.contains("task_started") || head.contains("task_complete") || head.contains("turn_aborted") {
                        offset = pos
                        break
                    }
                }
                if offset > 0 || pos == 0 { break }
            }
        }
        try file.seek(toOffset:offset)
        var buffer = Data()
        while let chunk = try file.read(upToCount:65536), !chunk.isEmpty {
            buffer.append(chunk)
            guard let last = buffer.lastIndex(of:10) else { continue }
            for line in buffer[...last].split(separator:10) { turn.consume(line) }
            offset += UInt64(buffer.distance(from:buffer.startIndex,to:last)+1)
            buffer.removeSubrange(...last)
        }
    }
}

struct Snapshot {
    var codexConnected = false
    var claudeSessions = [String:ClaudeSessions.Match]()
    var rows = [Activity]()
    var status = [Agent:String]()
}

final class Monitor {
    private var claude = ClaudeSessions()
    private var desktop = ClaudeDesktop()
    private var qoderRuns = QoderRuns()
    private var logs = [String:LogCursor]()
    private let root: URL
    init(root:URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex")) {
        self.root = root
    }
    func scan(_ enabled:Set<Agent>) -> Snapshot {
        var result = Snapshot()
        if enabled.contains(.codex) {
            do {
                result.rows = try codex()
                result.codexConnected = true
                result.status[.codex] = L("已连接 · 本机会话")
            } catch { result.status[.codex] = L("未能读取本机会话库") }
        } else { logs.removeAll() }
        var sources = enabled.subtracting([.codex])
        if enabled.contains(.qwenWork), QwenSessions.available {
            do {
                result.rows += try QwenSessions.read()
                result.status[.qwenWork] = L("已连接 · 只读本机会话")
                sources.remove(.qwenWork)
            } catch {
                result.status[.qwenWork] = L("会话库不可读，尝试 Hook")
            }
        }
        var grouped = Hook.read(sources)
        if sources.contains(.qoder) {
            grouped[.qoder] = qoderRuns.visible(grouped[.qoder] ?? [])
        }
        for agent in sources {
            let events = grouped[agent] ?? []
            result.rows += events
            result.status[agent] = events.map(\.date).max().map {
                L("最近事件 · ") + $0.formatted(.dateTime.year().month().day().hour().minute().locale(AppLanguage.current.locale))
            } ?? result.status[agent] ?? agent.connectionStatus
        }
        result.claudeSessions = claude.resolve(&result.rows)
        if enabled.contains(.claude) {
            let local = desktop.scan()
            result.rows += local
            if !local.isEmpty {result.status[.claude] = String(format:L("桌面记录 %d 条 · Code "),local.count) + (result.status[.claude] ?? "")}
        } else {desktop = ClaudeDesktop()}
        ReadReceipts.loadAntigravityTitles(&result.rows)
        result.rows = ReadReceipts.filter(result.rows)
        return result
    }

    private func codex() throws -> [Activity] {
        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        let path = root.appendingPathComponent("state_5.sqlite").path
        guard sqlite3_open_v2(path,&db,SQLITE_OPEN_READONLY,nil) == SQLITE_OK else { throw CocoaError(.fileReadUnknown) }
        sqlite3_busy_timeout(db,300)
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        // A receipt for an earlier turn must never clear a newer completion.
        // Older Codex installations can lack the receipt table altogether.
        let hasSource = sqlite3_table_column_metadata(db,nil,"threads","thread_source",nil,nil,nil,nil,nil) == SQLITE_OK
        // Guardian reviews and spawned agents can both have a NULL agent_role.
        // Filter before LIMIT so they cannot crowd out recent user threads.
        var filters = ["t.archived=0", "t.agent_role IS NULL"]
        if hasSource {
            filters.append("coalesce(t.thread_source,'') NOT IN ('guardian_review','subagent')")
        }
        if sqlite3_table_column_metadata(db,nil,"threads","source",nil,nil,nil,nil,nil) == SQLITE_OK {
            filters.append("CASE WHEN json_valid(t.source) THEN json_type(t.source,'$.subagent') IS NULL ELSE 1 END")
        }
        func query(receipts: Bool) -> String {
            let receipt = receipts ? "r.first_unread_turn,r.last_published_turn" : "NULL,NULL"
            let source = hasSource ? "t.thread_source" : "NULL"
            let join = receipts ? "LEFT JOIN thread_read_receipts r ON r.thread_id = t.id" : ""
            return """
            SELECT t.id,t.rollout_path,substr(coalesce(nullif(t.name,''),t.title,''),1,100),t.cwd,\(receipt),\(source)
            FROM threads t \(join) WHERE \(filters.joined(separator:" AND "))
            ORDER BY t.updated_at DESC LIMIT 64
            """
        }
        let receiptsAvailable = sqlite3_prepare_v2(db,query(receipts:true),-1,&stmt,nil) == SQLITE_OK
        if !receiptsAvailable {
            guard sqlite3_prepare_v2(db,query(receipts:false),-1,&stmt,nil) == SQLITE_OK else {
                throw CocoaError(.fileReadCorruptFile)
            }
        }
        func column(_ i:Int32) -> String {
            sqlite3_column_text(stmt,i).map { String(cString:$0) } ?? ""
        }
        var rows = [Activity]()
        var paths = Set<String>()
        while sqlite3_step(stmt) == SQLITE_ROW {
            let file = column(1)
            guard file.hasPrefix(root.path + "/sessions/"),
                  let attr = try? FileManager.default.attributesOfItem(atPath:file),
                  let modified = attr[.modificationDate] as? Date, modified.timeIntervalSinceNow > -86400*7 else {continue}
            paths.insert(file)
            do { try logs[file,default:LogCursor()].update(file) } catch { continue }
            guard let turn = logs[file]?.turn, let phase = turn.phase,
                  phase == .done || modified.timeIntervalSinceNow > -21600 else { continue }
            if phase == .done, column(4).isEmpty {
                // Scheduled heartbeats can run in agent-created threads without publishing a reply.
                if receiptsAvailable && ["automation","agent_created_thread"].contains(column(6)) {continue}
                let readID = column(5)
                if !readID.isEmpty, turn.completedID == readID {continue}
            }
            let title = column(2).split(separator:"\n").first.map(String.init) ?? L("Codex 会话")
            rows.append(Activity(agent:.codex,thread:column(0),title:title,
                                 project:URL(fileURLWithPath:column(3)).lastPathComponent,phase:phase,date:turn.date))
        }
        logs = logs.filter { paths.contains($0.key) }
        return rows
    }
}
