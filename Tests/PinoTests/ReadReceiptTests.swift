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
