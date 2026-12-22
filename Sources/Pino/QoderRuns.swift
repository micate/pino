import Foundation

struct QoderRuns {
    private let logs:URL
    private var cache = [String:(date:Date,hidden:Bool)]()

    init(home:URL = FileManager.default.homeDirectoryForCurrentUser) {
        logs = home.appendingPathComponent(".qoder/logs")
    }

    mutating func visible(_ rows:[Activity]) -> [Activity] {
        var projects:[URL]?
        var next = [String:(date:Date,hidden:Bool)]()
        defer {cache = next}
        return rows.filter { row in
            if let hit = cache[row.thread], hit.date == row.date {
                next[row.thread] = hit
                return !hit.hidden
            }
            if projects == nil {
                projects = try? FileManager.default.contentsOfDirectory(at:logs.appendingPathComponent("sessions"),
                                                                        includingPropertiesForKeys:nil)
            }
            let hidden = isBatch(row.thread,projects:projects ?? [])
            next[row.thread] = (row.date,hidden)
            return !hidden
        }
    }

    // The segment filename identifies the run. Never read the transcript or cache argv.
    private func isBatch(_ session:String,projects:[URL]) -> Bool {
        guard Hook.valid(session) else {return false}
        let fm = FileManager.default
        for project in projects {
            let dir = project.appendingPathComponent(session).appendingPathComponent("segments")
            guard let names = try? fm.contentsOfDirectory(atPath:dir.path),
                  let latest = names.filter({$0.hasSuffix(".jsonl")}).max() else {continue}
            let run = String(latest.dropLast(6))
            guard !run.isEmpty, !run.hasPrefix(".") else {return false}
            let file = logs.appendingPathComponent("runs").appendingPathComponent(run).appendingPathComponent("manifest.json")
            guard let handle = try? FileHandle(forReadingFrom:file) else {return false}
            defer {try? handle.close()}
            guard let data = try? handle.read(upToCount:262144),
                  let manifest = try? JSONSerialization.jsonObject(with:data) as? [String:Any],
                  manifest["run_id"] as? String == run,
                  let args = manifest["argv"] as? [String] else {return false}
            return Self.isBatch(args)
        }
        return false
    }

    static func isBatch(_ argv:[String]) -> Bool {
        argv.prefix(while:{$0 != "--"}).contains { $0 == "-p" || $0 == "--print" || $0.hasPrefix("--print=") }
    }
}
