import Foundation
import SQLite3

enum QwenSessions {
    static let database = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".qwenworkcn/.harness/flash-cli/qwenwork/qwenwork.db")
    static var available:Bool {FileManager.default.fileExists(atPath:database.path)}

    static func read(_ url:URL = database, now:Date = Date()) throws -> [Activity] {
        var db:OpaquePointer?
        defer {sqlite3_close(db)}
        guard sqlite3_open_v2(url.path,&db,SQLITE_OPEN_READONLY,nil) == SQLITE_OK else {throw CocoaError(.fileReadUnknown)}
        sqlite3_busy_timeout(db,250)
        // Read the session title and lifecycle metadata only, never message bodies.
        let sql = """
        WITH recent AS (
          SELECT id,title FROM session WHERE parent_id IS NULL AND time_archived IS NULL
          AND time_updated >= ? ORDER BY time_updated DESC LIMIT 64
        )
        SELECT s.id,m.id,m.time_created,json_extract(m.data,'$.role'),
               json_extract(m.data,'$.finish'),json_extract(m.data,'$.time.completed'),
               json_type(m.data,'$.error') IS NOT NULL,s.title
        FROM recent s JOIN message m ON m.rowid=(
            SELECT rowid FROM message WHERE session_id=s.id ORDER BY time_created DESC,rowid DESC LIMIT 1
        )
        """
        var stmt:OpaquePointer?
        defer {sqlite3_finalize(stmt)}
        guard sqlite3_prepare_v2(db,sql,-1,&stmt,nil) == SQLITE_OK else {throw CocoaError(.fileReadCorruptFile)}
        sqlite3_bind_int64(stmt,1,Int64((now.timeIntervalSince1970-604800)*1000))
        var rows = [Activity]()
        func value(_ index:Int32) -> String {
            sqlite3_column_text(stmt,index).map {String(cString:$0)} ?? ""
        }
        while true {
            let code = sqlite3_step(stmt)
            if code == SQLITE_DONE {return rows}
            guard code == SQLITE_ROW else {throw CocoaError(.fileReadUnknown)}
            let id = value(0), role = value(3), finish = value(4)
            guard Hook.valid(id), ["user","assistant"].contains(role), sqlite3_column_int(stmt,6) == 0 else {continue}
            let completed = sqlite3_column_int64(stmt,5)
            let done = role == "assistant" && finish == "stop" && completed > 0
            guard done || finish == "tool-calls" || (finish.isEmpty && completed == 0) else {continue}
            let date = Date(timeIntervalSince1970:Double(done ? completed : sqlite3_column_int64(stmt,2))/1000)
            guard now.timeIntervalSince(date) < (done ? 604800 : 21600) else {continue}
            let title = Activity.displayTitle(value(7))
            rows.append(Activity(agent:.qwenWork,thread:id,title:title ?? (Agent.qwenWork.displayName + " · " + id.suffix(8)),
                                 project:L("本机会话"),phase:done ? .done:.running,date:date,turn:value(1)))
        }
    }
}
