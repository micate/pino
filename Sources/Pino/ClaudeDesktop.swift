import Foundation

enum ClaudeMode:String,Codable { case code = "Code", cowork = "Cowork", chat = "Chat" }

extension Activity {
    var isClaudeCode:Bool {agent == .claude && (claudeMode ?? .code) == .code}
    var sourceLabel:String {
        agent == .claude ? "Claude · " + (claudeMode ?? .code).rawValue : agent.displayName
    }
    var claudeDesktopLink:URL? {
        guard agent == .claude, !isClaudeCode, ClaudeDesktop.valid(thread) else {return nil}
        // Local Chat uses the same local session router as Cowork, not a web chat UUID.
        return URL(string:"claude://claude.ai/cowork/" + thread)
    }
}

struct ClaudeDesktop {
    static let directory = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/Claude/local-agent-mode-sessions")
    static func valid(_ id:String) -> Bool {
        id.hasPrefix("local_") && UUID(uuidString:String(id.dropFirst(6))) != nil
    }

    private struct Metadata:Decodable {
        let sessionId:String
        let cliSessionId, sessionType, title, parentSessionId, mainChatSessionId:String?
        let isArchived:Bool?
        var mode:ClaudeMode? {
            guard isArchived != true, parentSessionId == nil, mainChatSessionId == nil else {return nil}
            switch sessionType {
            case nil,"scheduled": return .cowork
            case "chat","main_chat": return .chat
            default: return nil
            }
        }
    }

    // Decode lifecycle metadata only. No message, tool input or result body is retained.
    private struct Event:Decodable {
        struct Message:Decodable {
            struct Block:Decodable {let type:String?}
            let content:[Block]?
            enum CodingKeys:String,CodingKey {case content}
            init(from decoder:Decoder) throws {
                let fields = try decoder.container(keyedBy:CodingKeys.self)
                content = try? fields.decode([Block].self,forKey:.content)
            }
        }
        let message:Message?
        let type:String
        let subtype, uuid, session_id, parent_tool_use_id, _audit_timestamp:String?
        let is_error, isSynthetic:Bool?
    }
    private struct State {
        var offset:UInt64 = 0
        var modified = Date.distantPast
        var phase:Phase?
        var turn:String?
        var date = Date.distantPast
        var pending = Set<String>()

        mutating func consume(_ e:Event, session:String) {
            guard e.parent_tool_use_id == nil, e.session_id == nil || e.session_id == session,
                  let stamp = e._audit_timestamp,
                  let time = try? Date.ISO8601FormatStyle(includingFractionalSeconds:true).parse(stamp) else {return}
            switch e.type {
            case "user":
                guard e.isSynthetic != true, e.message?.content?.contains(where:{$0.type == "tool_result"}) != true,
                      let id = e.uuid, Hook.valid(id) else {return}
                pending.removeAll()
                turn = id
                phase = .running
            case "system" where phase == .running || phase == .waiting:
                guard let id = e.uuid else {return}
                switch e.subtype {
                case "permission_request": pending.insert(id)
                case "permission_response","permission_auto_approved","permission_auto_denied": pending.remove(id)
                default: return
                }
                phase = pending.isEmpty ? .running : .waiting
            case "result" where phase == .running || phase == .waiting:
                phase = e.subtype == "success" && e.is_error != true ? .done : nil
                pending.removeAll()
            default: return
            }
            date = time
        }

        mutating func update(_ file:URL, session:String, size:UInt64, modified:Date) throws {
            guard self.modified != modified || offset != size else {return}
            let handle = try FileHandle(forReadingFrom:file)
            defer {try? handle.close()}
            let limit:UInt64 = 4 * 1024 * 1024
            if offset >= size || size - offset > limit {self = State()}
            let start = offset == 0 && size > limit ? size - limit : offset
            try handle.seek(toOffset:start)
            let data = try handle.read(upToCount:Int(size - start)) ?? Data()
            guard let last = data.lastIndex(of:10) else {return}
            let decoder = JSONDecoder()
            let skip = offset == 0 && start > 0
            for line in data[..<last].split(separator:10,omittingEmptySubsequences:false).dropFirst(skip ? 1 : 0) {
                if let event = try? decoder.decode(Event.self,from:line) {consume(event,session:session)}
            }
            offset = start + UInt64(last + 1)
            self.modified = modified
        }
    }

    private struct Cached {
        let metadata:Metadata
        let modified:Date
        let audit:URL
        var state:State
    }
    private var states = [URL:Cached]()
    mutating func scan(root:URL = directory,now:Date = Date()) -> [Activity] {
        func directory(_ url:URL) -> Bool {
            let info = try? url.resourceValues(forKeys:[.isDirectoryKey,.isSymbolicLinkKey])
            return info?.isDirectory == true && info?.isSymbolicLink == false
        }
        func children(_ dir:URL) -> [URL] {
            guard directory(dir) else {return []}
            return (try? FileManager.default.contentsOfDirectory(at:dir,
                includingPropertiesForKeys:[.contentModificationDateKey,.fileSizeKey,.isRegularFileKey,.isSymbolicLinkKey],
                options:.skipsHiddenFiles)) ?? []
        }
        let cutoff = now.addingTimeInterval(-604800)
        var candidates = [(URL,Date)]()
        for org in children(root).flatMap(children) {
            for file in children(org) where file.pathExtension == "json" && Self.valid(file.deletingPathExtension().lastPathComponent) {
                guard let info = try? file.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey,.contentModificationDateKey]),
                      info.isRegularFile == true, info.isSymbolicLink == false, (info.fileSize ?? Int.max) <= 4_194_304,
                      let modified = info.contentModificationDate, modified > cutoff else {continue}
                candidates.append((file,modified))
            }
        }
        var next = [URL:Cached](), rows = [String:Activity]()
        var seen = Set<String>()
        for (file,metadataDate) in candidates.sorted(by:{$0.1 > $1.1}).prefix(64) {
            let previous = states[file]
            let meta:Metadata
            if let previous, previous.modified == metadataDate {meta = previous.metadata}
            else {
                guard let data = try? Data(contentsOf:file),
                      let decoded = try? JSONDecoder().decode(Metadata.self,from:data) else {continue}
                meta = decoded
            }
            guard let mode = meta.mode, file.lastPathComponent == meta.sessionId + ".json" else {continue}
            let id = meta.sessionId
            guard seen.insert(id).inserted else {rows[id] = nil;continue}
            let org = file.deletingLastPathComponent()
            let bare = String(id.dropFirst(6))
            let full = org.appendingPathComponent(id)
            let folder = directory(full) ? full : org.appendingPathComponent(String(bare.prefix(8)))
            let audit = folder.appendingPathComponent("audit.jsonl")
            guard directory(folder),
                  let info = try? audit.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey,.contentModificationDateKey]),
                  info.isRegularFile == true, info.isSymbolicLink == false, let size = info.fileSize, size > 0,
                  let modified = info.contentModificationDate, modified > cutoff else {continue}
            var state = State()
            if let previous, previous.audit == audit, previous.metadata.cliSessionId == meta.cliSessionId {
                state = previous.state
            }
            do {try state.update(audit,session:meta.cliSessionId ?? bare,size:UInt64(size),modified:modified)}
            catch {continue}
            next[file] = Cached(metadata:meta,modified:metadataDate,audit:audit,state:state)
            guard let phase = state.phase, state.date > cutoff, state.date <= now.addingTimeInterval(60),
                  phase == .done || now.timeIntervalSince(state.date) < 21600 else {continue}
            rows[id] = Activity(agent:.claude,thread:id,title:Activity.displayTitle(meta.title) ?? (mode.rawValue+" · "+bare.prefix(8)),
                project:"",phase:phase,date:state.date,turn:state.turn,claudeMode:mode)
        }
        states = next
        return Array(rows.values)
    }
}
