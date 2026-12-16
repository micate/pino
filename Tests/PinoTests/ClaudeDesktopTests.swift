import XCTest
@testable import Pino

final class ClaudeDesktopTests:XCTestCase {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let uuid = "abcd1234-1234-1234-1234-123456789abc"
    var id:String {"local_" + uuid}
    var org:URL {root.appendingPathComponent("account/org")}
    var desktop = ClaudeDesktop()
    override func tearDown() {try? FileManager.default.removeItem(at:root)}

    func fixture(_ extra:[String:Any] = [:],short:Bool = false) throws -> URL {
        let dir = org.appendingPathComponent(short ? "abcd1234" : id)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
        var record = extra
        record["sessionId"] = id
        record["title"] = "整理资料"
        try JSONSerialization.data(withJSONObject:record).write(to:org.appendingPathComponent(id+".json"))
        return dir.appendingPathComponent("audit.jsonl")
    }
    func emit(_ file:URL,_ type:String,_ fields:[String:Any] = [:],partial:Bool = false) throws {
        var object = fields
        object["type"] = type
        object["_audit_timestamp"] = Date.ISO8601FormatStyle(includingFractionalSeconds:true).format(Date())
        object["session_id"] = fields["session_id"] ?? uuid
        var data = try JSONSerialization.data(withJSONObject:object)
        if !partial {data.append(10)}
        if !FileManager.default.fileExists(atPath:file.path) {try data.write(to:file);return}
        let handle = try FileHandle(forWritingTo:file)
        defer {try? handle.close()}
        try handle.seekToEnd()
        try handle.write(contentsOf:data)
    }
    func row() -> Activity? {desktop.scan(root:root).first}

    func testCoworkRounds() throws {
        let file = try fixture()
        try emit(file,"user",["uuid":"turn1","message":["content":"private"]])
        let first = try XCTUnwrap(row())
        XCTAssertEqual(first.phase,.running)
        XCTAssertEqual(first.sourceLabel,"Claude · Cowork")
        XCTAssertEqual(first.claudeDesktopLink?.absoluteString,"claude://claude.ai/cowork/"+id)
        XCTAssertFalse(first.isClaudeCode)
        XCTAssertNil(try JSONEncoder().encode(first).range(of:Data("private".utf8)))
        for key in ["one","two"] {try emit(file,"system",["subtype":"permission_request","uuid":key])}
        try emit(file,"system",["subtype":"permission_response","uuid":"one"])
        XCTAssertEqual(row()?.phase,.waiting)
        try emit(file,"system",["subtype":"permission_auto_approved","uuid":"two"])
        try emit(file,"result",["subtype":"success","parent_tool_use_id":"child"])
        XCTAssertEqual(row()?.phase,.running)
        try emit(file,"result",["subtype":"success","is_error":false])
        XCTAssertEqual(row()?.phase,.done)
        try emit(file,"user",["uuid":"turn2"])
        XCTAssertNotEqual(row()?.stamp,first.stamp)
        try emit(file,"result",["subtype":"success","is_error":true])
        XCTAssertNil(row())
    }
    func testLocalChatAndPartialLines() throws {
        let file = try fixture(["sessionType":"chat","cliSessionId":"other"],short:true)
        try emit(file,"user",["uuid":"wrong"])
        XCTAssertNil(row())
        try emit(file,"user",["uuid":"right","session_id":"other"])
        try emit(file,"result",["session_id":"other","subtype":"success"],partial:true)
        let chat = try XCTUnwrap(row())
        XCTAssertEqual(chat.phase,.running)
        XCTAssertEqual(chat.sourceLabel,"Claude · Chat")
        XCTAssertEqual(chat.title,"整理资料")
        XCTAssertEqual(chat.claudeDesktopLink?.absoluteString,"claude://claude.ai/cowork/"+id)
        let handle = try FileHandle(forWritingTo:file)
        try handle.seekToEnd()
        try handle.write(contentsOf:Data([10]))
        try handle.close()
        XCTAssertEqual(row()?.phase,.done)
        try Data().write(to:file)
        XCTAssertNil(row())
    }
    func testExcludedSessionsAndLegacyCode() throws {
        for fields:[String:Any] in [["isArchived":true],["parentSessionId":"parent"],["sessionType":"dispatch_child"]] {
            let file = try fixture(fields)
            try emit(file,"user",["uuid":"excluded"])
            XCTAssertNil(row())
        }
        let code = Activity(agent:.claude,thread:"old",title:"",project:"",phase:.done,date:Date())
        XCTAssertEqual(code.id,"Claude Code:old")
        XCTAssertEqual(code.agent.displayName,"Claude")
        XCTAssertEqual(code.sourceLabel,"Claude · Code")
        XCTAssertTrue(code.isClaudeCode)
        XCTAssertNil(code.claudeDesktopLink)
    }
}
