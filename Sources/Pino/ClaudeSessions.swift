import Foundation

// Claude Desktop 19.28495.1 stores Code records under <account>/<org>/local_*.json.
// Never import a CLI transcript or initiate a session takeover to navigate.
struct ClaudeSessions {
    private struct Record:Decodable {
        let sessionId:String
        let cliSessionId:String?
        let title:String?
        let isArchived:Bool?
        var thread:String {cliSessionId ?? String(sessionId.dropFirst("local_".count))}
    }

    struct Match {
        let file:URL
        let title:String?

        func link(for row:Activity) -> URL? {
            guard ClaudeSessions.eligible(row), let record = ClaudeSessions.read(file),
                  record.thread == row.thread else {return nil}
            return URL(string:"claude://code/continue?session=" + record.sessionId)
        }
    }

    private static func eligible(_ row:Activity) -> Bool {
        row.isClaudeCode && TaskHost.target(row) == TaskHost.desktop[.claude] && Hook.valid(row.thread)
    }

    private static func read(_ file:URL) -> Record? {
        guard file.lastPathComponent.range(of:#"\Alocal_[A-Za-z0-9-]{1,64}\.json\z"#,options:.regularExpression) != nil,
              let info = try? file.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey]),
              info.isRegularFile == true, info.isSymbolicLink == false, let size = info.fileSize, size <= 4_194_304,
              let data = try? Data(contentsOf:file), let record = try? JSONDecoder().decode(Record.self,from:data),
              record.sessionId + ".json" == file.lastPathComponent, record.isArchived != true else {return nil}
        return record
    }

    private var index = [String:Match]()
    private var refreshed = Date.distantPast
    private var threads = Set<String>()

    mutating func resolve(_ rows:inout [Activity], root:URL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/Claude/claude-code-sessions")) -> [String:Match] {
        let wanted = Set(rows.filter(Self.eligible).map(\.thread))
        if wanted != threads || Date().timeIntervalSince(refreshed) >= 15 {
            threads = wanted
            refreshed = Date()
            index.removeAll()
            guard !wanted.isEmpty else {return [:]}
            let fm = FileManager.default
            func children(_ dir:URL) -> [URL] {
                guard let info = try? dir.resourceValues(forKeys:[.isDirectoryKey,.isSymbolicLinkKey]),
                      info.isDirectory == true, info.isSymbolicLink == false else {return []}
                return (try? fm.contentsOfDirectory(at:dir,includingPropertiesForKeys:[.contentModificationDateKey],
                                                    options:.skipsHiddenFiles)) ?? []
            }
            var seen = Set<String>()
            let cutoff = Date().addingTimeInterval(-8 * 86400)
            for org in children(root).flatMap(children) {
                for file in children(org) where file.lastPathComponent.hasPrefix("local_") && file.pathExtension == "json" {
                    guard let modified = try? file.resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate,
                          modified > cutoff, let record = Self.read(file), wanted.contains(record.thread) else {continue}
                    guard seen.insert(record.thread).inserted else {index[record.thread] = nil; continue}
                    index[record.thread] = Match(file:file,title:Activity.displayTitle(record.title))
                }
            }
        }
        for i in rows.indices where Self.eligible(rows[i]) {
            if let title = index[rows[i].thread]?.title {rows[i].title = title}
        }
        return index
    }
}
