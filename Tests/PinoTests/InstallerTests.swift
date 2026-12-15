import XCTest
@testable import Pino

final class InstallerTests:XCTestCase {
    let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    override func tearDown(){try? FileManager.default.removeItem(at:home)}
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
