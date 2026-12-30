import XCTest
import SQLite3
@testable import Pino

final class PinoTests:XCTestCase {
    func testExternalDisplayCentersStrip() {
        let rows = [Phase.running,.waiting,.done].enumerated().map { i,phase in
            Activity(agent:Agent.allCases[i],thread:"task",title:"",project:"",phase:phase,date:Date())
        }
        for items in [[],[rows[0]],[rows[2]],rows] {
            for open in [false,true] {
                let g = Geometry.make(gap:0,bar:26,rows:items,open:open,maxHeight:400)
                if !open {XCTAssertEqual(g.height,26)}
                XCTAssertGreaterThan(g.width,0)
                XCTAssertEqual(g.anchorOffset,g.width/2)
            }
        }
        let notch = Geometry.make(gap:160,bar:32,rows:rows,open:false,maxHeight:400)
        XCTAssertEqual(notch.anchorOffset,notch.left+80)
    }
    func testBadgeCompression() {
        for n in 1...10 {
            let rows = Agent.allCases.prefix(n).flatMap { agent in
                [Phase.running,.done].map { phase in
                    Activity(agent:agent,thread:UUID().uuidString,title:"",project:"",phase:phase,date:Date())
                }
            }
            let layout = Geometry.make(gap:160,bar:32,rows:rows,open:false,maxHeight:400)
            XCTAssertEqual(layout.left,min(CGFloat(n*22+8),108))
            XCTAssertEqual(layout.right,layout.left)
            let strip = BadgeStrip(layout.summaries.filter { !$0.id.done })
            XCTAssertEqual(strip.items.map(strip.slot).reduce(8 + strip.overflowWidth,+),layout.left,accuracy:0.001)
            XCTAssertEqual(strip.dense,n >= 5)
            XCTAssertEqual(strip.hidden,n > 6 ? n-5 : 0)
            let open = Geometry.make(gap:160,bar:32,rows:rows,open:true,maxHeight:400)
            XCTAssertEqual(open.rows.count,n*2)
            XCTAssertLessThanOrEqual(open.width,392)
            for gap: CGFloat in [12,160,185,220] {
                let expanded = Geometry.make(gap:gap,bar:32,rows:rows,open:true,maxHeight:400)
                XCTAssertGreaterThan(expanded.right - Geometry.openInset,layout.right - Geometry.closedInset)
                XCTAssertGreaterThan(expanded.left - Geometry.openInset,layout.left - Geometry.closedInset)
            }
            XCTAssertEqual(strip.pitch == nil,n <= 4)
            let asymmetric = Geometry.make(gap:160,bar:32,rows:rows.filter { $0.phase == .running } + [rows[1]],open:false,maxHeight:400)
            XCTAssertEqual(asymmetric.left,layout.left)
            XCTAssertEqual(asymmetric.right,30)
        }
    }

    func testCodexReadReceiptWithoutLogChanges() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:root)}
        let folder = root.appendingPathComponent("sessions")
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        let file = folder.appendingPathComponent("thread.jsonl")
        let line = #"{"timestamp":"2026-12-15T09:01:02Z","type":"event_msg","payload":{"type":"task_complete","turn_id":"latest"}}"#
        try Data((line+"\n").utf8).write(to:file)
        var db:OpaquePointer?
        XCTAssertEqual(sqlite3_open(root.appendingPathComponent("state_5.sqlite").path,&db),SQLITE_OK)
        defer {sqlite3_close(db)}
        func sql(_ statement:String) {
            XCTAssertEqual(sqlite3_exec(db,statement,nil,nil,nil),SQLITE_OK)
        }
        sql("CREATE TABLE threads(id,rollout_path,name,title,cwd,archived,agent_role,updated_at)")
        sql("INSERT INTO threads VALUES('id','\(file.path)','test','','',0,NULL,1)")
        let monitor = Monitor(root:root)
        func count() -> Int {monitor.scan([.codex]).rows.count}
        XCTAssertEqual(count(),1)
        sql("ALTER TABLE threads ADD COLUMN source TEXT")
        for source in [#"{"subagent":{"other":"guardian"}}"#, #"{"subagent":{"thread_spawn":{"depth":1}}}"#] {
            sql("UPDATE threads SET source='\(source)'")
            XCTAssertEqual(count(),0)
        }
        sql("UPDATE threads SET source='vscode'")
        XCTAssertEqual(count(),1)
        sql("CREATE TABLE thread_read_receipts(thread_id,first_unread_turn,last_published_turn)")
        XCTAssertEqual(count(),1)
        sql("INSERT INTO thread_read_receipts VALUES('id',NULL,'previous')")
        XCTAssertEqual(count(),1)
        sql("UPDATE thread_read_receipts SET last_published_turn='latest',first_unread_turn='latest'")
        XCTAssertEqual(count(),1)
        sql("UPDATE thread_read_receipts SET first_unread_turn=NULL")
        XCTAssertEqual(count(),0)
        sql("ALTER TABLE threads ADD COLUMN thread_source TEXT")
        sql("UPDATE thread_read_receipts SET first_unread_turn='latest'")
        for source in ["guardian_review","subagent"] {
            sql("UPDATE threads SET thread_source='\(source)'")
            XCTAssertEqual(count(),0)
        }
        sql("DELETE FROM thread_read_receipts")
        sql("UPDATE threads SET thread_source='user'")
        XCTAssertEqual(count(),1)
        for source in ["automation","agent_created_thread"] {
            sql("UPDATE threads SET thread_source='\(source)'")
            XCTAssertEqual(count(),0)
            sql("INSERT INTO thread_read_receipts VALUES('id','latest','latest')")
            XCTAssertEqual(count(),1)
            sql("UPDATE thread_read_receipts SET first_unread_turn=NULL")
            XCTAssertEqual(count(),0)
            sql("DELETE FROM thread_read_receipts")
        }
        try Data((line.replacingOccurrences(of:"task_complete",with:"task_started")+"\n").utf8).write(to:file)
        XCTAssertEqual(monitor.scan([.codex]).rows.first?.phase,.running)
        sql("UPDATE threads SET thread_source='subagent'")
        XCTAssertEqual(count(),0)
    }

    func testIncrementalLog() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:file)}
        let started = #"{"timestamp":"2026-12-15T09:01:02.012Z","type":"event_msg","payload":{"type":"task_started"}}"#
        let ended = started.replacingOccurrences(of:"task_started",with:"task_complete")
        let body = started+"\n"+String(repeating:"{}\n",count:26000)+ended
        try Data(body.utf8).write(to:file)
        var log = LogCursor()
        try log.update(file.path)
        XCTAssertEqual(log.turn.phase,.running)
        let handle = try FileHandle(forWritingTo:file)
        try handle.seekToEnd()
        try handle.write(contentsOf:Data([10]))
        try handle.close()
        try log.update(file.path)
        XCTAssertEqual(log.turn.phase,.done)
        try Data((started+"\n").utf8).write(to:file)
        try log.update(file.path)
        XCTAssertEqual(log.turn.phase,.running)
    }
    func testLifecycle() {
        var turn = Turn()
        func event(_ type:String) {
            let data = Data(#"{"timestamp":"2026-12-15T09:01:02.012Z","type":"event_msg","payload":{"type":"\#(type)"}}"#.utf8)
            turn.consume(data[...])
        }
        event("task_started")
        XCTAssertEqual(turn.phase,.running)
        turn.consume(Data(#"{"timestamp":"2026-12-15T09:01:03Z","type":"response_item","payload":{"type":"function_call","name":"request_user_input","call_id":"abc"}}"#.utf8)[...])
        XCTAssertEqual(turn.phase,.waiting)
        turn.consume(Data(#"{"timestamp":"2026-12-15T09:01:04Z","type":"response_item","payload":{"type":"function_call_output","call_id":"abc"}}"#.utf8)[...])
        XCTAssertEqual(turn.phase,.running)
        event("turn_aborted")
        XCTAssertNil(turn.phase)
        event("task_started")
        event("task_complete")
        XCTAssertEqual(turn.phase,.done)
    }

    func testCodexTypeAfterLongArguments() {
        var turn = Turn()
        let padding = String(repeating:" ",count:300)
        let line = #"{"timestamp":"2026-12-15T09:01:03Z","type":"response_item","payload":{"arguments":"\#(padding){}","name":"request_user_input","call_id":"a","type":"function_call"}}"#
        turn.consume(Data(line.utf8)[...])
        XCTAssertEqual(turn.phase,.waiting)
    }

    func testCodexAsyncInput() throws {
        var turn = Turn()
        func send(_ payload:[String:Any]) throws {
            let data = try JSONSerialization.data(withJSONObject:[
                "timestamp":"2026-12-15T09:01:03Z","type":"response_item","payload":payload
            ])
            turn.consume(data[...])
        }
        func reply(_ id:String, _ index:Int) throws {
            let key = #"["request_user_input_async","\#(id)",\#(index)]"#
            let data = try JSONSerialization.data(withJSONObject:[["questionItemId":key,"answer":"A"]])
            let text = "<send_user_message_question_reply>\n" + String(decoding:data,as:UTF8.self)
                + "\n</send_user_message_question_reply>\n"
            try send(["type":"message","role":"user","content":[["type":"input_text","text":text]]])
        }
        let ask = ["type":"function_call","name":"request_user_input_async","call_id":"a",
                   "arguments":#"{"questions":[{"title":"First"},{"title":"Second"}]}"#]
        try send(ask)
        try send(["type":"function_call_output","call_id":"a","output":#"{"accepted":true}"#])
        XCTAssertEqual(turn.phase,.waiting)
        try send(["type":"function_call","name":"request_user_input","call_id":"b"])
        try send(["type":"function_call_output","call_id":"b"])
        try reply("other",0)
        try reply("a",1)
        try reply("a",1)
        XCTAssertEqual(turn.phase,.waiting)
        try reply("a",0)
        XCTAssertEqual(turn.phase,.running)

        try send(ask)
        try send(["type":"function_call_output","call_id":"a","output":#"{"accepted":false}"#])
        XCTAssertEqual(turn.phase,.running)
        try send(ask)
        turn.consume(Data(#"{"timestamp":"2026-12-15T09:01:04Z","type":"event_msg","payload":{"type":"task_complete"}}"#.utf8)[...])
        try reply("a",0)
        try reply("a",1)
        XCTAssertEqual(turn.phase,.done)
    }

    func testHooks() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:dir)}
        func send(_ kind:String,_ status:String = "") throws {
            try Hook.receive(Data(#"{"hook_event_name":"\#(kind)","conversation_id":"test","status":"\#(status)"}"#.utf8),at:dir)
        }
        let path = dir.appendingPathComponent("Cursor-test.json")
        try send("beforeSubmitPrompt")
        try send("stop","aborted")
        XCTAssertFalse(FileManager.default.fileExists(atPath:path.path))
        try send("stop","completed")
        XCTAssertEqual(try JSONDecoder().decode(Activity.self,from:Data(contentsOf:path)).phase,.done)
    }

    func testNotch() {
        func layout(_ phases:[Phase]) -> Geometry {
            Geometry.make(gap:160,bar:32,rows:phases.map{Activity(agent:.codex,thread:"1",title:"",project:"",phase:$0,date:Date())},open:false,maxHeight:400)
        }
        XCTAssertEqual(layout([]).width,160)
        XCTAssertEqual(layout([.waiting,.running]).right,0)
        XCTAssertEqual(layout([.done]).left,0)
        let mixed = layout([.done,.running,.waiting])
        XCTAssertGreaterThan(mixed.right,0)
        XCTAssertEqual(mixed.summaries.map(\.count),[2,1])
        XCTAssertEqual(mixed.summaries.first?.row.phase,.waiting)
        let both = layout([.done,.running,.done])
        XCTAssertEqual(both.summaries.map(\.row.phase),[.running,.done])
        XCTAssertEqual(both.summaries.map(\.count),[1,2])
        XCTAssertEqual(both.left,layout([.running]).left)
        XCTAssertEqual(both.right,layout([.done,.done]).right)
        XCTAssertEqual(layout([.done,.done]).summaries.map(\.count),[2])
        XCTAssertGreaterThan(layout(Array(repeating:.running,count:10)).left,mixed.left)
    }

    @MainActor func testAgentLogos() {
        for agent in Agent.allCases {
            XCTAssertTrue(Agent.logos[agent]?.isValid == true,agent.rawValue)
        }
    }
}
