import XCTest
@testable import Pino

final class SourceTests:XCTestCase {
    private let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    override func tearDown() {
        try? FileManager.default.removeItem(at:dir)
        super.tearDown()
    }
    private func send(_ agent:Agent, _ name:String, _ fields:[String:Any] = [:]) throws {
        var payload = fields
        payload["hook_event_name"] = name
        payload[agent == .copilot ? "sessionId" : agent == .antigravity ? "conversationId" : "session_id"] = "same"
        payload["prompt"] = "SENSITIVE"
        try Hook.receive(JSONSerialization.data(withJSONObject:payload),source:agent.key,name:name,at:dir)
    }
    private func row(_ agent:Agent) -> Activity? {Hook.read([agent],at:dir)[agent]?.first}

    func testQoderQuestionWithoutPermissionRequest() throws {
        try send(.qoder,"UserPromptSubmit")
        try send(.qoder,"PreToolUse",["tool_name":"Bash"])
        XCTAssertEqual(row(.qoder)?.phase,.running)
        for end in ["PostToolUse","PostToolUseFailure"] {
            try send(.qoder,"PreToolUse",["tool_name":"AskUserQuestion"])
            XCTAssertEqual(row(.qoder)?.phase,.waiting)
            try send(.qoder,"PostToolUse",["tool_name":"Read"])
            XCTAssertEqual(row(.qoder)?.phase,.waiting)
            try send(.qoder,end,["tool_name":"AskUserQuestion"])
            XCTAssertEqual(row(.qoder)?.phase,.running)
        }
    }

    func testLocalClients() throws {
        for agent in [Agent.qoder,.qwenWork,.claude] {
            try send(agent,"UserPromptSubmit",["cwd":"/private/Example"])
            XCTAssertEqual(row(agent)?.phase,.running)
        }
        try send(.qwenWork,"Notification",["notification_type":"idle_prompt"])
        XCTAssertEqual(row(.qwenWork)?.phase,.running)
        try send(.qwenWork,"Notification",["notification_type":"permission_prompt"])
        XCTAssertEqual(row(.qwenWork)?.phase,.waiting)
        XCTAssertEqual(row(.qoder)?.phase,.running)
        try send(.qoder,"PermissionRequest")
        try send(.qwenWork,"PostToolUseFailure")
        XCTAssertEqual(row(.qwenWork)?.phase,.running)
        XCTAssertEqual(row(.qoder)?.phase,.waiting)
        try send(.qoder,"PostToolUse")
        XCTAssertEqual(row(.qoder)?.phase,.running)
        try send(.qoder,"Stop")
        let before = try XCTUnwrap(row(.qoder))
        XCTAssertEqual(before.phase,.done)
        XCTAssertEqual(before.project,"Example")
        try send(.qoder,"Stop")
        try send(.qoder,"SessionEnd")
        XCTAssertEqual(row(.qoder),before)
        try send(.qwenWork,"SessionEnd")
        XCTAssertNil(row(.qwenWork))
        try send(.claude,"StopFailure")
        XCTAssertNil(row(.claude))
        let text = try String(contentsOf:dir.appendingPathComponent("Qoder-same.json"),encoding:.utf8)
        XCTAssertFalse(text.contains("SENSITIVE"))
        XCTAssertFalse(text.contains("private"))
    }
    func testInvalidAndNestedEvents() throws {
        let data = Data(#"{"hook_event_name":"Stop","session_id":"same"}"#.utf8)
        try Hook.receive(data,source:"qoder",name:"UserPromptSubmit",at:dir)
        try Hook.receive(data,source:"unknown",name:"Stop",at:dir)
        try send(.qoder,"UserPromptSubmit",["parent_session_id":"parent"])
        try send(.antigravity,"PreInvocation",["rootConversationId":"parent"])
        try Hook.receive(Data(#"{"session_id":"../bad"}"#.utf8),source:"qoder",name:"UserPromptSubmit",at:dir)
        XCTAssertTrue(Hook.read(Set(Agent.allCases),at:dir).isEmpty)
    }
    func testOtherAdapters() throws {
        for (event,payload) in [("userPromptSubmitted","UserPromptSubmit"),("agentStop","Stop")] {
            let data = Data(#"{"session_id":"same","hook_event_name":"\#(payload)","stop_reason":"end_turn"}"#.utf8)
            try Hook.receive(data,source:"copilot",name:event,at:dir)
        }
        XCTAssertEqual(row(.copilot)?.phase,.done)
        try send(.copilot,"userPromptSubmitted")
        try send(.copilot,"errorOccurred")
        try send(.copilot,"agentStop")
        XCTAssertNil(row(.copilot))
        try send(.copilot,"userPromptSubmitted")
        try send(.copilot,"agentStop")
        XCTAssertEqual(row(.copilot)?.phase,.done)
        try send(.antigravity,"PreInvocation")
        try send(.antigravity,"Stop",["terminationReason":"USER_CANCELED","fullyIdle":true])
        XCTAssertNil(row(.antigravity))
        try send(.antigravity,"PreInvocation")
        try send(.antigravity,"Stop",["terminationReason":"NO_TOOL_CALL","fullyIdle":false])
        XCTAssertEqual(row(.antigravity)?.phase,.running)
        try send(.antigravity,"Stop",["terminationReason":"NO_TOOL_CALL","fullyIdle":true])
        XCTAssertEqual(row(.antigravity)?.phase,.done)
        try send(.gemini,"BeforeAgent")
        try send(.gemini,"AfterAgent")
        XCTAssertEqual(row(.gemini)?.phase,.done)
    }
    func testPiTitle() throws {
        for (index,title) in ["","整理周报","新标题"," "].enumerated() {
            let event:[String:Any] = ["v":1,"source":"pi","session":"same","turn":"t","seq":index+1,
                                     "kind":["started","waiting","resolved","completed"][index],"title":title]
            try Hook.receive(JSONSerialization.data(withJSONObject:event),generic:true,at:dir)
            XCTAssertEqual(row(.pi)?.title,["Pi · same","整理周报","新标题","Pi · same"][index])
        }
    }
    func testGenericSequence() throws {
        func emit(_ turn:String,_ seq:Int,_ kind:String,_ request:String = "r") throws {
            let event:[String:Any] = ["v":1,"source":"custom","session":"s","turn":turn,"kind":kind,"request":request,"seq":seq]
            try Hook.receive(JSONSerialization.data(withJSONObject:event),generic:true,at:dir)
        }
        try emit("a",1,"started")
        try emit("a",2,"waiting")
        try emit("a",3,"waiting","other")
        try emit("a",4,"resolved")
        try emit("a",3,"completed")
        XCTAssertEqual(row(.custom)?.phase,.waiting)
        try emit("a",5,"resolved","other")
        XCTAssertEqual(row(.custom)?.phase,.running)
        try emit("a",6,"completed")
        XCTAssertEqual(row(.custom)?.phase,.done)
        try emit("b",1,"started")
        try emit("a",7,"completed")
        XCTAssertEqual(row(.custom)?.phase,.running)
        try emit("b",2,"cancelled")
        XCTAssertNil(row(.custom))
    }
    func testGrokBuildGenerations() throws {
        func emit(_ event:String,_ generation:String,_ status:String = "",parent:String = "") throws {
            let payload:[String:Any] = ["hook_event_name":event,"conversation_id":"same",
                "generation_id":generation,"status":status,"workspace_roots":["/private/Studio"],
                "parent_tool_call_id":parent,"prompt":"SENSITIVE"]
            try Hook.receive(JSONSerialization.data(withJSONObject:payload),source:"cursor",name:event,at:dir)
        }
        try emit("beforeSubmitPrompt","a")
        try emit("beforeSubmitPrompt","b")
        try emit("stop","a","completed")
        try emit("sessionEnd","a")
        try emit("stop","b","completed",parent:"nested")
        XCTAssertEqual(row(.cursor)?.phase,.running)
        XCTAssertEqual(row(.cursor)?.project,"Studio")
        try emit("stop","b","completed")
        try emit("beforeSubmitPrompt","b")
        XCTAssertEqual(row(.cursor)?.phase,.done)
        try emit("beforeSubmitPrompt","c")
        try emit("stop","c","error")
        XCTAssertNil(row(.cursor))
    }

    func testAntigravityExecution() throws {
        func emit(_ event:String,_ execution:String,parent:String = "",error:String = "") throws {
            let payload:[String:Any] = ["hookEventName":event,"conversationId":"same","executionId":execution,
                "parentConversationId":parent,"rootConversationId":"","cwd":"","workspacePaths":["/tmp/App"],
                "terminationReason":"TERMINAL_STEP_TYPE","fullyIdle":true,"error":error,"lastUserInput":"SENSITIVE"]
            try Hook.receive(JSONSerialization.data(withJSONObject:payload),source:"antigravity",name:event,at:dir)
        }
        try emit("PreInvocation","child",parent:"other")
        XCTAssertNil(row(.antigravity))
        try emit("PreInvocation","a")
        try emit("PreInvocation","b")
        try emit("Stop","a")
        XCTAssertEqual(row(.antigravity)?.phase,.running)
        XCTAssertEqual(row(.antigravity)?.project,"App")
        try emit("Stop","b")
        XCTAssertEqual(row(.antigravity)?.phase,.done)
        let data = try Data(contentsOf:dir.appendingPathComponent("Antigravity-same.json"))
        XCTAssertNil(data.range(of:Data("SENSITIVE".utf8)))
        try emit("PreInvocation","c")
        try emit("Stop","c",error:"failed")
        XCTAssertNil(row(.antigravity))
    }

    func testConfig() throws {
        XCTAssertEqual(Set(Agent.allCases.map(\.key)).count,Agent.allCases.count)
        for agent in Agent.allCases where !agent.events.isEmpty {
            let config = Hook.config(agent)
            let json = try XCTUnwrap(JSONSerialization.jsonObject(with:Data(config.utf8)) as? [String:Any])
            let hooks = try XCTUnwrap(json[agent == .antigravity ? "pino":"hooks"] as? [String:Any])
            XCTAssertEqual(Set(hooks.keys),Set(agent.events))
            for event in agent.events {XCTAssertTrue(config.contains("--hook \(agent.key) \(event)"))}
        }
    }
}
