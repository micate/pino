import AppKit
import Darwin

struct Installer {
    typealias Object = [String:Any]
    struct Receipt:Codable {
        let original:Data?
        let installed:Data
        let template:Data
    }
    struct Conflict:LocalizedError {
        var errorDescription:String? {L("配置格式不兼容、已被修改或存在同名命令。请检查配置，原文件未覆盖。")}
    }
    let agent:Agent
    let file:URL
    let folder:URL
    var receipt:URL {folder.appendingPathComponent(agent.key + ".json")}
    var managed:Bool {FileManager.default.fileExists(atPath:receipt.path)}
    var template:Data {Data(Hook.config(agent).utf8)}
    var detected:Bool {
        if let id = agent.bundleID, NSWorkspace.shared.urlForApplication(withBundleIdentifier:id) != nil {return true}
        return FileManager.default.fileExists(atPath:file.deletingLastPathComponent().path)
    }
    init(_ agent:Agent, home:URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.agent = agent
        file = home.appendingPathComponent(String((agent.configPath ?? "").dropFirst(2)))
        folder = home.appendingPathComponent("Library/Application Support/Pino/Installations")
    }
    func object(_ data:Data?) throws -> Object {
        guard let data else {return [:]}
        guard let o = try JSONSerialization.jsonObject(with:data) as? Object else {throw Conflict()}
        return o
    }
    private func merge(_ input:Data?, template:Data, removing:Bool, original:Data? = nil) throws -> Data {
        let key = agent == .antigravity ? "pino":"hooks"
        let config = try object(template)
        var root = try object(input)
        let before = try object(original)
        let prior = before[key] as? Object ?? [:]
        guard let additions = config[key] as? Object,
              var hooks = (root[key] ?? Object()) as? Object else {throw Conflict()}
        // Older receipts may predate newly supported events.
        for event in additions.keys {
            guard var groups = (hooks[event] ?? [Any]()) as? [Any],
                  let item = (additions[event] as? [NSDictionary])?.first else {throw Conflict()}
            if removing {
                guard let index = groups.lastIndex(where:{ ($0 as? NSDictionary) == item }) else {continue}
                groups.remove(at:index)
            } else {
                // Never adopt a hand-written command or another installation.
                for group in groups {
                    guard let values = group as? Object else {throw Conflict()}
                    let handlers = values["hooks"] as? [Object] ?? [values]
                    for handler in handlers {
                        if let cmd = (handler["command"] ?? handler["bash"]) as? String,
                           cmd.contains("Pino") && cmd.contains("--hook") {throw Conflict()}
                    }
                }
                groups.append(item)
            }
            hooks[event] = groups.isEmpty && prior[event] == nil ? nil : groups
        }
        if let version = config["version"] as? Int {
            if removing {
                if before["version"] == nil && root["version"] as? Int == version {root.removeValue(forKey:"version")}
            } else {
                if root["version"] != nil && root["version"] as? Int != version {throw Conflict()}
                root["version"] = version
            }
        }
        root[key] = hooks.isEmpty && before[key] == nil ? nil : hooks
        let result = try JSONSerialization.data(withJSONObject:root,options:[.prettyPrinted,.sortedKeys,.withoutEscapingSlashes])
        guard NSDictionary(dictionary:try object(result)).isEqual(to:root) else {throw Conflict()}
        return result
    }
    private func load() throws -> Data? {
        let fm = FileManager.default
        if (try? fm.destinationOfSymbolicLink(atPath:file.path)) != nil {throw Conflict()}
        guard fm.fileExists(atPath:file.path) else {return nil}
        guard try fm.attributesOfItem(atPath:file.path)[.type] as? FileAttributeType == .typeRegular else {throw Conflict()}
        return try Data(contentsOf:file)
    }
    func state() -> String {
        guard managed else {return detected ? "已发现":"接入"}
        guard let record = try? JSONDecoder().decode(Receipt.self,from:Data(contentsOf:receipt)),
              record.template == template, let current = try? load() else {return "修复"}
        if current == record.installed {return "卸载"}
        guard agent != .pi, let root = try? object(current), let expected = try? object(record.template) else {return "修复"}
        let key = agent == .antigravity ? "pino":"hooks"
        guard let hooks = root[key] as? Object, let groups = expected[key] as? Object else {return "修复"}
        return agent.events.allSatisfy { event in
            guard let item = (groups[event] as? [NSDictionary])?.first else {return false}
            return (hooks[event] as? [NSDictionary])?.contains(item) == true
        } ? "卸载":"修复"
    }
    func apply(install:Bool) throws {
        guard agent.configPath != nil else {throw Conflict()}
        let fm = FileManager.default
        try fm.createDirectory(at:folder,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        let fd = open(folder.appendingPathComponent(".lock").path,O_CREAT|O_RDWR|O_NOFOLLOW,0o600)
        guard fd >= 0 else {throw Conflict()}
        defer {close(fd)}
        guard flock(fd,LOCK_EX|LOCK_NB) == 0 else {throw Conflict()}
        let old = managed ? try Data(contentsOf:receipt) : nil
        let record = try old.map {try JSONDecoder().decode(Receipt.self,from:$0)}
        if !install && record == nil {return}
        let current = try load()
        var base = current
        if let record, let current {
            if current == record.installed {base = record.original}
            else {
                guard agent != .pi else {throw Conflict()}
                base = try merge(current,template:record.template,removing:true,original:record.original)
            }
        }
        var next = base
        if install {
            if agent == .pi && base != nil {throw Conflict()}
            next = agent == .pi ? template : try merge(base,template:template,removing:false)
        }
        guard try load() == current else {throw Conflict()}
        if next == current && install && record != nil {return}
        try fm.createDirectory(at:file.deletingLastPathComponent(),withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        if let current, current != next {
            let backup = folder.appendingPathComponent(agent.key + "-" + UUID().uuidString + ".bak")
            try current.write(to:backup,options:.withoutOverwriting)
            try fm.setAttributes([.posixPermissions:0o600],ofItemAtPath:backup.path)
        }
        if install, let next {
            try JSONEncoder().encode(Receipt(original:base,installed:next,template:template)).write(to:receipt,options:.atomic)
        }
        do {
            guard try load() == current else {throw Conflict()}
            if let next, next != current {
                let mode = (try? fm.attributesOfItem(atPath:file.path)[.posixPermissions] as? Int) ?? 0o600
                let temp = file.deletingLastPathComponent().appendingPathComponent(".pino-" + UUID().uuidString)
                defer {try? fm.removeItem(at:temp)}
                guard fm.createFile(atPath:temp.path,contents:next,attributes:[.posixPermissions:mode]),
                      try load() == current, rename(temp.path,file.path) == 0 else {throw Conflict()}
            } else if next == nil && current != nil {try fm.removeItem(at:file)}
        } catch {
            if install {
                if let old {try old.write(to:receipt,options:.atomic)} else {try fm.removeItem(at:receipt)}
            }
            throw error
        }
        if !install {try fm.removeItem(at:receipt)}
    }
}
