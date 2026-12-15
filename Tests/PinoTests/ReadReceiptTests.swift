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
