import XCTest
@testable import Pino

final class QoderRunsTests:XCTestCase {
    func testBatchFlags() {
        XCTAssertTrue(QoderRuns.isBatch(["-p","prompt","--output-format","json"]))
        XCTAssertTrue(QoderRuns.isBatch(["--print","--output-format=stream-json"]))
        XCTAssertTrue(QoderRuns.isBatch(["-p","prompt","--no-session-persistence"]))
        XCTAssertFalse(QoderRuns.isBatch(["--sdk"]))
        XCTAssertFalse(QoderRuns.isBatch(["--output-format","json"]))
        XCTAssertTrue(QoderRuns.isBatch(["-n","-p","prompt"]))
        XCTAssertTrue(QoderRuns.isBatch(["-p","prompt","--output-format","text"]))
        XCTAssertTrue(QoderRuns.isBatch(["-p","--","prompt"]))
        XCTAssertTrue(QoderRuns.isBatch(["--print=prompt"]))
        XCTAssertFalse(QoderRuns.isBatch(["--","-p"]))
        XCTAssertFalse(QoderRuns.isBatch(["--permission-mode","default","--no-session-persistence"]))
    }

    func testSessionRunAcrossHostsAndResume() throws {
        let fm = FileManager.default
        let home = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? fm.removeItem(at:home)}
        let logs = home.appendingPathComponent(".qoder/logs")
        let segments = logs.appendingPathComponent("sessions/project/s/segments")
        try fm.createDirectory(at:segments,withIntermediateDirectories:true)
        func run(_ id:String,_ args:[String]) throws {
            let dir = logs.appendingPathComponent("runs").appendingPathComponent(id)
            try fm.createDirectory(at:dir,withIntermediateDirectories:true)
            try Data().write(to:segments.appendingPathComponent(id + ".jsonl"))
            let data = try JSONSerialization.data(withJSONObject:["run_id":id,"argv":args])
            try data.write(to:dir.appendingPathComponent("manifest.json"))
        }
        var row = Activity(agent:.qoder,thread:"s",title:"",project:"project",phase:.running,date:Date())
        var runs = QoderRuns(home:home)
        XCTAssertEqual(runs.visible([row]),[row])
        try run("001",["-n","-p","prompt","--tools","Bash"])
        for host in [TaskHost.qoder,"com.openai.codex","com.apple.Terminal","unknown",nil] {
            row.hostBundleID = host
            for phase in Phase.allCases {
                row.phase = phase
                row.date.addTimeInterval(1)
                XCTAssertTrue(runs.visible([row]).isEmpty)
            }
        }
        try run("002",["--sdk"])
        row.date.addTimeInterval(1)
        XCTAssertEqual(runs.visible([row]),[row])
    }
}
