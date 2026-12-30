import XCTest
import SQLite3
@testable import Pino

final class InstallerTests:XCTestCase {
    let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    override func tearDown(){try? FileManager.default.removeItem(at:home)}
    func testQwenLocalRounds() throws {
        try FileManager.default.createDirectory(at:home,withIntermediateDirectories:true)
        let file = home.appendingPathComponent("qwenwork.db")
        var db:OpaquePointer?
        XCTAssertEqual(sqlite3_open(file.path,&db),SQLITE_OK)
        defer {sqlite3_close(db)}
        func sql(_ s:String){XCTAssertEqual(sqlite3_exec(db,s,nil,nil,nil),SQLITE_OK)}
        let now = Date(timeIntervalSince1970:1000000)
        sql("CREATE TABLE session(id,parent_id,time_archived,time_updated,title); CREATE TABLE message(id,session_id,time_created,data)")
        sql("INSERT INTO session VALUES('s',null,null,1000000000,null),('child','s',null,1000000000,'子任务')")
        sql(#"INSERT INTO message VALUES('a','s',999999999,'{"role":"user"}'),('b','child',999999999,'{"role":"user"}')"#)
        func rows() throws -> [Activity] {try QwenSessions.read(file,now:now)}
        XCTAssertEqual(try rows().map(\.phase),[.running])
        XCTAssertEqual(try rows().first?.title,Agent.qwenWork.displayName + " · s")
        sql("UPDATE session SET title='   ' WHERE id='s'")
        XCTAssertEqual(try rows().first?.title,Agent.qwenWork.displayName + " · s")
        sql("UPDATE session SET title='  整理周报\n第二行' WHERE id='s'")
        XCTAssertEqual(try rows().first?.title,"整理周报")
        sql(#"INSERT INTO message VALUES('c','s',1000000000,'{"role":"assistant","finish":"tool-calls"}')"#)
        XCTAssertEqual(try rows().first?.phase,.running)
        sql(#"UPDATE message SET data='{"role":"assistant","finish":"stop","time":{"completed":1000000000}}' WHERE id='c'"#)
        XCTAssertEqual(try rows().first?.phase,.done)
        XCTAssertEqual(try rows().first?.turn,"c")
        XCTAssertEqual(try rows().first?.title,"整理周报")
        sql(#"UPDATE message SET data='{"role":"assistant","error":{"name":"aborted"}}' WHERE id='c'"#)
        XCTAssertTrue(try rows().isEmpty)
    }
    func testAntigravityTitles() throws {
        let folder = home.appendingPathComponent(".gemini/antigravity")
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        var rows = [Agent.antigravity,.cursor].map {
            Activity(agent:$0,thread:"same",title:"fallback",project:"",phase:.running,date:Date())
        }
        ReadReceipts.loadAntigravityTitles(&rows,home:home)
        XCTAssertEqual(rows.first?.title,"fallback")
        var db:OpaquePointer?
        XCTAssertEqual(sqlite3_open(folder.appendingPathComponent("conversation_summaries.db").path,&db),SQLITE_OK)
        defer {sqlite3_close(db)}
        let sql = "CREATE TABLE conversation_summaries(conversation_id,title); INSERT INTO conversation_summaries VALUES('same','  项目检查')"
        XCTAssertEqual(sqlite3_exec(db,sql,nil,nil,nil),SQLITE_OK)
        ReadReceipts.loadAntigravityTitles(&rows,home:home)
        XCTAssertEqual(rows.map(\.title),["项目检查","fallback"])
    }
    func testRoundTrip() throws {
        for agent in Agent.allCases where agent.configPath != nil {
            let i = Installer(agent,home:home)
            try i.apply(install:true)
            let first = try Data(contentsOf:i.file)
            try i.apply(install:true)
            XCTAssertEqual(try Data(contentsOf:i.file),first)
            XCTAssertEqual(i.state(),"卸载")
            try i.apply(install:false)
            try i.apply(install:false)
            XCTAssertFalse(FileManager.default.fileExists(atPath:i.file.path))
        }
    }
    func testPreserveChanges() throws {
        for agent in [Agent.qoder,.qwenWork] {
            let i = Installer(agent,home:home)
            let initial = Data(#"{ "hooks":{"Stop":[{"hooks":[{"command":"other"}]}]}, "other":5 }"#.utf8)
            try FileManager.default.createDirectory(at:i.file.deletingLastPathComponent(),withIntermediateDirectories:true)
            try initial.write(to:i.file)
            try i.apply(install:true)
            try i.apply(install:false)
            XCTAssertEqual(try Data(contentsOf:i.file),initial)
            try i.apply(install:true)
            var edited = try i.object(Data(contentsOf:i.file))
            var hooks = try XCTUnwrap(edited["hooks"] as? Installer.Object)
            var groups = try XCTUnwrap(hooks["Stop"] as? [Installer.Object])
            XCTAssertEqual(groups.count,2)
            groups.append(["hooks":[["command":"new"]]])
            hooks["Stop"] = groups
            edited["hooks"] = hooks
            edited["more"] = true
            try JSONSerialization.data(withJSONObject:edited).write(to:i.file)
            try i.apply(install:false)
            let expected = try i.object(Data(#"{"hooks":{"Stop":[{"hooks":[{"command":"other"}]},{"hooks":[{"command":"new"}]}]},"other":5,"more":true}"#.utf8))
            XCTAssertEqual(try i.object(Data(contentsOf:i.file)) as NSDictionary, expected as NSDictionary)
        }
    }
    func testRepairOlderQoderHooksAfterClientEdit() throws {
        let i = Installer(.qoder,home:home)
        try i.apply(install:true)
        var hooks = try XCTUnwrap(i.object(i.template)["hooks"] as? Installer.Object)
        hooks.removeValue(forKey:"PreToolUse")
        let old = try JSONSerialization.data(withJSONObject:["hooks":hooks])
        let record = Installer.Receipt(original:nil,installed:old,template:old)
        try JSONEncoder().encode(record).write(to:i.receipt)
        hooks["PreToolUse"] = [["matcher":"Read","hooks":[["command":"other"]]]]
        try JSONSerialization.data(withJSONObject:["hooks":hooks]).write(to:i.file)
        XCTAssertEqual(i.state(),"修复")
        try i.apply(install:true)
        let updated = try XCTUnwrap(i.object(Data(contentsOf:i.file))["hooks"] as? Installer.Object)
        let groups = try XCTUnwrap(updated["PreToolUse"] as? [Installer.Object])
        XCTAssertEqual(groups.compactMap{$0["matcher"] as? String},["Read","AskUserQuestion"])
        XCTAssertEqual(i.state(),"卸载")
    }

    func testRefuseConflicts() throws {
        for agent in [Agent.qoder,.pi] {
            let i = Installer(agent,home:home)
            try FileManager.default.createDirectory(at:i.file.deletingLastPathComponent(),withIntermediateDirectories:true)
            let bytes = Data(#"{"hooks":{"Stop":"unrecognized"}}"#.utf8)
            try bytes.write(to:i.file)
            XCTAssertThrowsError(try i.apply(install:true))
            XCTAssertEqual(try Data(contentsOf:i.file),bytes)
            XCTAssertFalse(i.managed)
        }
    }
}
