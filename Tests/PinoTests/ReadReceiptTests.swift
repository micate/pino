import XCTest
import SQLite3
@testable import Pino

final class ReadReceiptTests:XCTestCase {
    let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let date = Date(timeIntervalSince1970:1700000000)
    override func tearDown() {try? FileManager.default.removeItem(at:home)}
    func sql(_ file:String,_ query:String) throws {
        let path = home.appendingPathComponent(file)
        try FileManager.default.createDirectory(at:path.deletingLastPathComponent(),withIntermediateDirectories:true)
        var db:OpaquePointer?
        defer {sqlite3_close(db)}
        XCTAssertEqual(sqlite3_open(path.path,&db),SQLITE_OK)
        XCTAssertEqual(sqlite3_exec(db,query,nil,nil,nil),SQLITE_OK)
    }
    func item(_ agent:Agent) -> Activity {
        Activity(agent:agent,thread:"s",title:"",project:"",phase:.done,date:date,turn:"a")
    }
    func testClaudeDesktopCode() throws {
        let org = home.appendingPathComponent("account/org")
        try FileManager.default.createDirectory(at:org,withIntermediateDirectories:true)
        func write(_ name:String,_ json:String) throws {
            try Data(json.utf8).write(to:org.appendingPathComponent(name + ".json"),options:.atomic)
        }
        try write("local_abc",#"{"sessionId":"local_abc","cliSessionId":"s","title":"  修正布局\n备注"}"#)
        var desktop = item(.claude)
        desktop.hostBundleID = "com.anthropic.claudefordesktop"
        var terminal = desktop
        terminal.hostBundleID = "com.apple.Terminal"
        var rows = [desktop,terminal,item(.cursor)]
        func resolve() -> ClaudeSessions.Match? {
            var sessions = ClaudeSessions()
            return sessions.resolve(&rows,root:home)["s"]
        }
        let match = try XCTUnwrap(resolve())
        XCTAssertEqual(rows.map(\.title),["修正布局","",""])
        XCTAssertEqual(match.link(for:desktop)?.absoluteString,"claude://code/continue?session=local_abc")
        XCTAssertNil(match.link(for:terminal))
        XCTAssertNil(match.link(for:item(.cursor)))
        try write("local_s",#"{"sessionId":"local_s"}"#)
        XCTAssertNil(resolve())
        try write("local_abc",#"{"sessionId":"local_abc","cliSessionId":"s","isArchived":true}"#)
        XCTAssertNil(match.link(for:desktop))
        XCTAssertEqual(resolve()?.link(for:desktop)?.absoluteString,"claude://code/continue?session=local_s")
        try write("local_s",#"{"sessionId":"local_other","cliSessionId":"s"}"#)
        XCTAssertNil(resolve())
    }

    func testAntigravityConversationLinks() throws {
        let base = "https://127.0.0.1:51230"
        let hub = try XCTUnwrap(URL(string:base + "/c/old"))
        func matches(_ value:String) throws -> Bool {
            AntigravityNavigation.matches(try XCTUnwrap(URL(string:value)),document:hub,thread:"abc-123")
        }
        XCTAssertTrue(try matches(base + "/c/abc-123"))
        XCTAssertTrue(try matches(base + "/c/abc-123?project=studio"))
        for suffix in ["/c/abc-1234","/c/abc-123/other","/c/abc-123?prompt=go","/c/abc-123#other","/c/abc-123+other"] {
            XCTAssertFalse(try matches(base + suffix))
        }
        XCTAssertFalse(try matches("https://127.0.0.1:51231/c/abc-123"))
        XCTAssertFalse(try matches("https://example.com/c/abc-123"))
    }
    func testGrokBuildConversationLink() {
        func link(_ id:String,host:String? = nil) -> URL? {
            TaskHost.cursorLink(Activity(agent:.cursor,thread:id,title:"",project:"",phase:.done,
                                         date:date,turn:"generation",hostBundleID:host))
        }
        let id = "ab123456-7890-1234-5678-1234567890ab"
        XCTAssertEqual(link(id)?.absoluteString,"cursor://anysphere.cursor-deeplink/agent?id=" + id)
        XCTAssertEqual(link(id,host:"com.todesktop.230313mzl4w4u92"),link(id))
        XCTAssertNil(link(id,host:"com.apple.Terminal"))
        for invalid in ["","abc&prompt=example","../chat","a#b","a%20b"] {
            XCTAssertNil(link(invalid))
        }
        XCTAssertNil(TaskHost.cursorLink(item(.antigravity)))
        XCTAssertNil(TaskHost.cursorLink(item(.qoder)))
    }
    func testTaskHostSelection() throws {
        XCTAssertEqual(TaskHost.target(item(.qwenWork)),"cn.qwenwork.desktop.mac")
        XCTAssertEqual(TaskHost.target(item(.qoder)),"com.qoder.app")
        XCTAssertEqual(TaskHost.target(item(.copilot)),"com.microsoft.VSCode")
        XCTAssertNil(TaskHost.target(item(.gemini)))
        var row = item(.claude)
        row.hostBundleID = "com.apple.Terminal"
        let saved = try JSONEncoder().encode(row)
        XCTAssertEqual(TaskHost.target(try JSONDecoder().decode(Activity.self,from:saved)),"com.apple.Terminal")
        row.hostBundleID = "unknown.app"
        XCTAssertEqual(TaskHost.target(row),"com.anthropic.claudefordesktop")
        row = item(.pi)
        row.hostBundleID = "com.googlecode.iterm2"
        XCTAssertEqual(TaskHost.target(row),"com.googlecode.iterm2")
    }
    func testQoderNavigation() throws {
        let path = "com.qoder.app.stable/main.sqlite"
        func link() -> URL? {ReadReceipts.qoderLink(item(.qoder),support:home)}
        XCTAssertNil(link())
        try sql(path,"""
            CREATE TABLE chat_sessions(session_id,session_kind,execution_kind,archived,deleted_at);
            INSERT INTO chat_sessions VALUES('s','standard','local',0,NULL);
            """)
        XCTAssertEqual(link()?.absoluteString,"qoder://chat/open?sessionId=s")
        XCTAssertNil(ReadReceipts.qoderLink(item(.qwenWork),support:home))
        for change in ["archived=1","deleted_at=1","execution_kind='cloud'","session_kind='automationExecution'","session_id='other'"] {
            try sql(path,"UPDATE chat_sessions SET archived=0,deleted_at=NULL,execution_kind='local',session_kind='standard',"+change)
            XCTAssertNil(link())
        }
    }
    func testQoderTitles() throws {
        let path = "com.qoder.app.stable/main.sqlite"
        try sql(path,"CREATE TABLE chat_sessions(session_id,title); INSERT INTO chat_sessions VALUES('s','整理周报')")
        var a = item(.qoder)
        a.title = "Qoder · s"
        func title() -> String? {ReadReceipts.filter([a],support:home).first?.title}
        for phase in [Phase.running,.waiting,.done] {
            a.phase = phase
            XCTAssertEqual(title(),"整理周报")
        }
        try sql(path,"UPDATE chat_sessions SET title=' '")
        XCTAssertEqual(title(),a.title)
        try sql(path,"DELETE FROM chat_sessions")
        XCTAssertEqual(title(),a.title)
    }
    func testQoderInterruptionWithoutStopHook() throws {
        let path = "com.qoder.app.stable/main.sqlite"
        try sql(path,"""
        CREATE TABLE chat_sessions(session_id,unread);
        CREATE TABLE chat_session_messages(session_id,role,status,updated_at,sequence);
        INSERT INTO chat_sessions VALUES('s',1);
        INSERT INTO chat_session_messages VALUES('s','assistant','interrupted',1700000004000,9),
                                               ('s','system','completed',1700000001000,10);
        """)
        var row = item(.qoder)
        row.turn = nil
        func hidden() -> Bool {ReadReceipts.filter([row],support:home).isEmpty}
        row.phase = .running
        XCTAssertTrue(hidden())
        row.phase = .waiting
        XCTAssertTrue(hidden())
        row.phase = .running
        row.date = date.addingTimeInterval(5)
        XCTAssertFalse(hidden())
        row.date = date
        try sql(path,"INSERT INTO chat_session_messages VALUES('s','user','completed',1700000003000,11)")
        XCTAssertFalse(hidden())
    }
    func testQoder() throws {
        let path = "com.qoder.app.stable/main.sqlite"
        let a = item(.qoder)
        func count(_ age:Double = 10) -> Int {ReadReceipts.filter([a],support:home,now:date.addingTimeInterval(age)).count}
        XCTAssertEqual(count(),1)
        try sql(path,"""
        CREATE TABLE chat_sessions(session_id,unread);
        CREATE TABLE chat_session_messages(session_id,role,status,updated_at,sequence);
        INSERT INTO chat_sessions VALUES('s',1);
        INSERT INTO chat_session_messages VALUES('s','assistant','completed',1700000001000,1);
        """)
        XCTAssertEqual(count(),1)
        try sql(path,"UPDATE chat_sessions SET unread=0")
        XCTAssertEqual(count(2),1)
        XCTAssertEqual(count(),0)
        try sql(path,"UPDATE chat_session_messages SET updated_at=1699999990000")
        XCTAssertEqual(count(),1)
    }
    func testQwenDesktopTitles() throws {
        let path = "QwenWorkCN/data/agents.db"
        var row = item(.qwenWork)
        row.title = "New session - 2026-12-24T06:31:58"
        func title() -> String? {ReadReceipts.filter([row],support:home).first?.title}
        XCTAssertEqual(title(),row.title)
        try sql(path,"""
            CREATE TABLE chats(id,name);
            CREATE TABLE sub_chats(chat_id,ext);
            INSERT INTO chats VALUES('other','其他任务'),('c',' 宜搭自动回复 ');
            INSERT INTO sub_chats VALUES('other','{"engineSessionBindingV1":{"nativeSessionId":"ss"}}'),
                ('c','{"engineSessionBindingV1":{"nativeSessionId":"s"}}');
            """)
        for phase in [Phase.running,.waiting,.done] {
            row.phase = phase
            XCTAssertEqual(title(),"宜搭自动回复")
        }
        try sql(path,"UPDATE chats SET name=' ' WHERE id='c'")
        XCTAssertEqual(title(),row.title)
        try sql(path,"DELETE FROM sub_chats WHERE chat_id='c'")
        XCTAssertEqual(title(),row.title)
    }
    func testQwen() throws {
        let path = "QwenWorkCN/data/agents.db"
        var a = item(.qwenWork)
        func count() -> Int {ReadReceipts.filter([a],support:home).count}
        try sql(path,"""
        CREATE TABLE sub_chats(id,chat_id,ext);
        CREATE TABLE app_settings(key,value);
        INSERT INTO sub_chats VALUES('sub','c','{"engineSessionBindingV1":{"nativeSessionId":"s"}}');
        INSERT INTO app_settings VALUES('desktop-unread-journal:1','{"chatId":"c","read":["old"],"turns":[{"subChatId":"sub","turnId":"new","status":"completed","endedAt":"2023-11-14T22:13:20.030Z"}]}');
        """)
        XCTAssertEqual(count(),1)
        try sql(path,"UPDATE app_settings SET value=replace(value,'old','new')")
        XCTAssertEqual(count(),0)
        a.date = date.addingTimeInterval(1)
        XCTAssertEqual(count(),1)
        a.date = date
        a.phase = .running
        XCTAssertEqual(count(),1)
    }
    func testQwenReadAliasesStayWithinLatestTurn() throws {
        let path = "QwenWorkCN/data/agents.db"
        var row = item(.qwenWork)
        func visible() -> Bool {!ReadReceipts.filter([row],support:home).isEmpty}
        try sql(path,"""
        CREATE TABLE sub_chats(id,chat_id,ext);
        CREATE TABLE app_settings(key,value);
        INSERT INTO sub_chats VALUES('sub','c','{"engineSessionBindingV1":{"nativeSessionId":"s"}}');
        INSERT INTO app_settings VALUES('desktop-unread-journal:1','{
            "chatId":"c","aliases":{"receipt":"p","reply":"p","old":"previous"},
            "read":["old"],"turns":[
                {"subChatId":"sub","turnId":"reply","published":{"turnId":"p"},"status":"completed","endedAt":"2023-11-14T22:13:20.542Z"},
                {"subChatId":"sub","turnId":"old","status":"completed","endedAt":"2023-11-14T22:13:20.000Z"}
            ]}');
        """)
        XCTAssertTrue(visible())
        try sql(path,"UPDATE app_settings SET value=json_set(value,'$.read[0]','receipt')")
        XCTAssertFalse(visible())
        try sql(path,"UPDATE app_settings SET value=json_remove(value,'$.turns[0].published')")
        XCTAssertFalse(visible())
        row.date = date.addingTimeInterval(1)
        XCTAssertTrue(visible())
    }
    func testQuietBadges() {
        var a = item(.custom)
        XCTAssertTrue(a.showsBadge(at:date.addingTimeInterval(299)))
        XCTAssertFalse(a.showsBadge(at:date.addingTimeInterval(300)))
        for phase in [Phase.waiting,.running] {
            a.phase = phase
            XCTAssertTrue(a.showsBadge(at:date.addingTimeInterval(301)))
        }
    }
}
