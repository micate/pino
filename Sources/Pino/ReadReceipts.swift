import Foundation
import SQLite3

enum ReadReceipts {
    private static let qoderPath = "com.qoder.app.stable/main.sqlite"

    static func qoderLink(_ row:Activity, support:URL = FileManager.default.homeDirectoryForCurrentUser
                          .appendingPathComponent("Library/Application Support")) -> URL? {
        guard row.agent == .qoder, (1...128).contains(row.thread.utf8.count),
              row.thread.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") })
        else {return nil}
        var db:OpaquePointer?, stmt:OpaquePointer?
        defer {sqlite3_finalize(stmt); sqlite3_close(db)}
        // The desktop router rejects automation runs, even when they have a title.
        let sql = """
            SELECT 1 FROM chat_sessions WHERE session_id=? AND session_kind='standard'
            AND execution_kind='local' AND archived=0 AND deleted_at IS NULL
            """
        guard sqlite3_open_v2(support.appendingPathComponent(qoderPath).path,&db,SQLITE_OPEN_READONLY,nil) == SQLITE_OK,
              sqlite3_prepare_v2(db,sql,-1,&stmt,nil) == SQLITE_OK,
              sqlite3_bind_text(stmt,1,row.thread,-1,unsafeBitCast(-1,to:sqlite3_destructor_type.self)) == SQLITE_OK,
              sqlite3_step(stmt) == SQLITE_ROW else {return nil}
        return URL(string:"qoder://chat/open?sessionId=" + row.thread)
    }

    // Only correlate the newest reply. An older read turn must not hide a new one.
    private static let qoder = """
        SELECT s.unread,m.role,m.status,m.updated_at
        FROM chat_sessions s JOIN chat_session_messages m USING(session_id)
        WHERE s.session_id=? AND m.role IN ('assistant','user')
        ORDER BY m.sequence DESC LIMIT 1
        """
    private static let qwenTitle = """
        SELECT c.name FROM sub_chats s JOIN chats c ON c.id=s.chat_id
        WHERE json_valid(s.ext) AND json_extract(s.ext,'$.engineSessionBindingV1.nativeSessionId')=?
        LIMIT 1
        """
    private static let qwen = """
        WITH journals AS (
            SELECT value AS doc FROM app_settings WHERE key GLOB 'desktop-unread-journal:*'
        )
        -- Desktop read receipts and completed turns can use different aliases of the same ID.
        SELECT EXISTS(SELECT 1 FROM json_each(j.doc,'$.read') r
                      LEFT JOIN json_each(j.doc,'$.aliases') a ON a.key=r.value
                      WHERE r.value=json_extract(t.value,'$.turnId')
                         OR coalesce(a.value,r.value)=coalesce(
                            json_extract(t.value,'$.published.turnId'),b.value,json_extract(t.value,'$.turnId'))),
               json_extract(t.value,'$.status'),
               (julianday(json_extract(t.value,'$.endedAt'))-2440587.5)*86400.0
        FROM journals j JOIN sub_chats s ON s.chat_id=json_extract(j.doc,'$.chatId')
        JOIN json_each(j.doc,'$.turns') t ON s.id=json_extract(t.value,'$.subChatId')
        LEFT JOIN json_each(j.doc,'$.aliases') b ON b.key=json_extract(t.value,'$.turnId')
        WHERE json_extract(s.ext,'$.engineSessionBindingV1.nativeSessionId')=?
        ORDER BY 3 DESC LIMIT 1
        """

    static func filter(_ rows:[Activity], support:URL = FileManager.default.homeDirectoryForCurrentUser
                       .appendingPathComponent("Library/Application Support"), now:Date = Date()) -> [Activity] {
        var result = rows
        for agent in [Agent.qoder,.qwenWork] where rows.contains(where:{$0.agent == agent}) {
            let path = agent == .qoder ? qoderPath:"QwenWorkCN/data/agents.db"
            var db:OpaquePointer?, stmt:OpaquePointer?
            defer {sqlite3_finalize(stmt); sqlite3_close(db)}
            guard sqlite3_open_v2(support.appendingPathComponent(path).path,&db,SQLITE_OPEN_READONLY,nil) == SQLITE_OK else {continue}
            loadTitles(&result,agent:agent,db:db,sql:agent == .qoder ? "SELECT title FROM chat_sessions WHERE session_id=?" : qwenTitle)
            guard sqlite3_prepare_v2(db,agent == .qoder ? qoder:qwen,-1,&stmt,nil) == SQLITE_OK else {continue}
            result.removeAll { row in
                guard row.agent == agent, agent == .qoder || row.phase == .done else {return false}
                sqlite3_reset(stmt)
                guard sqlite3_bind_text(stmt,1,row.thread,-1,unsafeBitCast(-1,to:sqlite3_destructor_type.self)) == SQLITE_OK,
                      sqlite3_step(stmt) == SQLITE_ROW, sqlite3_column_type(stmt,0) == SQLITE_INTEGER else {return false}
                func text(_ i:Int32) -> String {sqlite3_column_text(stmt,i).map {String(cString:$0)} ?? ""}
                let time = row.date.timeIntervalSince1970
                if agent == .qoder {
                    guard text(1) == "assistant" else {return false}
                    let delta = sqlite3_column_double(stmt,3)/1000 - time
                    // Manual interruptions can skip Stop. Ignore interruptions older than the latest hook.
                    if text(2) == "interrupted" {return delta >= 0}
                    // Stop can precede the desktop client's final write by a few seconds.
                    return row.phase == .done && now.timeIntervalSince(row.date) >= 5 && (0...15).contains(delta)
                        && sqlite3_column_int(stmt,0) == 0 && text(2) == "completed"
                }
                let delta = sqlite3_column_double(stmt,2) - time
                return row.turn != nil && (-0.001...5).contains(delta)
                    && sqlite3_column_int(stmt,0) == 1 && text(1) == "completed"
            }
        }
        return result
    }

    static func loadAntigravityTitles(_ rows:inout [Activity], home:URL = FileManager.default.homeDirectoryForCurrentUser) {
        guard rows.contains(where:{$0.agent == .antigravity}) else {return}
        let path = home.appendingPathComponent(".gemini/antigravity/conversation_summaries.db").path
        var db:OpaquePointer?
        defer {sqlite3_close(db)}
        guard sqlite3_open_v2(path,&db,SQLITE_OPEN_READONLY,nil) == SQLITE_OK else {return}
        loadTitles(&rows,agent:.antigravity,db:db,sql:"SELECT title FROM conversation_summaries WHERE conversation_id=?")
    }

    private static func loadTitles(_ rows:inout [Activity],agent:Agent,db:OpaquePointer?,sql:String) {
        var stmt:OpaquePointer?
        defer {sqlite3_finalize(stmt)}
        guard sqlite3_prepare_v2(db,sql,-1,&stmt,nil) == SQLITE_OK else {return}
        for i in rows.indices where rows[i].agent == agent {
            sqlite3_reset(stmt)
            guard sqlite3_bind_text(stmt,1,rows[i].thread,-1,unsafeBitCast(-1,to:sqlite3_destructor_type.self)) == SQLITE_OK,
                  sqlite3_step(stmt) == SQLITE_ROW, let raw = sqlite3_column_text(stmt,0),
                  let title = Activity.displayTitle(String(cString:raw)) else {continue}
            rows[i].title = title
        }
    }
}

extension Activity {
    func showsBadge(at now:Date) -> Bool {
        phase != .done || now.timeIntervalSince(date) < 300
    }
}
