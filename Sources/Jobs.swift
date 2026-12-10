import Foundation

enum JobStatus: String, Codable {
    case scheduled, running, done, failed, cancelled

    var title: String {
        switch self {
        case .scheduled: return tr("status.scheduled")
        case .running: return tr("status.running")
        case .done: return tr("status.done")
        case .failed: return tr("status.failed")
        case .cancelled: return tr("status.cancelled")
        }
    }
}

struct CommitJob: Codable, Identifiable, Equatable {
    var id: String
    var repoPath: String
    var branch: String
    var files: [String]
    var message: String
    var date: Date
    var push: Bool
    var status: JobStatus
    var result: String?

    var repoName: String { (repoPath as NSString).lastPathComponent }
    var isOverdue: Bool { status == .scheduled && date < Date().addingTimeInterval(-60) }
}

enum Paths {
    static let home = FileManager.default.homeDirectoryForCurrentUser
    static let support = home.appendingPathComponent("Library/Application Support/GitScheduler")
    static let jobs = support.appendingPathComponent("jobs")
    static let logs = support.appendingPathComponent("logs")
    static let agents = home.appendingPathComponent("Library/LaunchAgents")

    static func ensure() {
        for url in [jobs, logs, agents] {
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        }
    }
}

enum JobStore {
    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    static func url(_ id: String) -> URL { Paths.jobs.appendingPathComponent("\(id).json") }
    static func logURL(_ id: String) -> URL { Paths.logs.appendingPathComponent("\(id).log") }

    static func load(_ id: String) -> CommitJob? {
        guard let data = try? Data(contentsOf: url(id)) else { return nil }
        return try? decoder.decode(CommitJob.self, from: data)
    }

    static func loadAll() -> [CommitJob] {
        Paths.ensure()
        let files = (try? FileManager.default.contentsOfDirectory(at: Paths.jobs, includingPropertiesForKeys: nil)) ?? []
        return files
            .filter { $0.pathExtension == "json" }
            .compactMap { try? decoder.decode(CommitJob.self, from: Data(contentsOf: $0)) }
            .sorted { $0.date > $1.date }
    }

    static func save(_ job: CommitJob) {
        Paths.ensure()
        guard let data = try? encoder.encode(job) else { return }
        try? data.write(to: url(job.id), options: .atomic)
    }

    static func delete(_ id: String) {
        try? FileManager.default.removeItem(at: url(id))
        try? FileManager.default.removeItem(at: logURL(id))
    }

    static func appendLog(_ id: String, _ text: String) {
        Paths.ensure()
        let stamp = ISO8601DateFormatter.string(from: Date(), timeZone: .current, formatOptions: [.withFullDate, .withFullTime, .withSpaceBetweenDateAndTime])
        let line = "[\(stamp)] \(text)\n"
        let fileURL = logURL(id)
        if let handle = try? FileHandle(forWritingTo: fileURL) {
            handle.seekToEndOfFile()
            handle.write(Data(line.utf8))
            try? handle.close()
        } else {
            try? Data(line.utf8).write(to: fileURL)
        }
    }
}

enum LaunchAgent {
    static let prefix = "com.artemershov.gitscheduler.job."

    static func label(_ id: String) -> String { prefix + id }
    static func plistURL(_ id: String) -> URL { Paths.agents.appendingPathComponent("\(label(id)).plist") }
    static var domain: String { "gui/\(getuid())" }

    static func install(_ job: CommitJob) throws {
        Paths.ensure()
        guard let executable = Bundle.main.executablePath else {
            throw NSError(domain: "GitScheduler", code: 1, userInfo: [NSLocalizedDescriptionKey: tr("error.noExecutable")])
        }
        let parts = Calendar.current.dateComponents([.month, .day, .hour, .minute], from: job.date)
        let plist: [String: Any] = [
            "Label": label(job.id),
            "ProgramArguments": [executable, "--run-job", job.id],
            "StartCalendarInterval": [
                "Month": parts.month ?? 1,
                "Day": parts.day ?? 1,
                "Hour": parts.hour ?? 0,
                "Minute": parts.minute ?? 0
            ],
            "StandardOutPath": JobStore.logURL(job.id).path,
            "StandardErrorPath": JobStore.logURL(job.id).path
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: plistURL(job.id), options: .atomic)
        let result = launchctl(["bootstrap", domain, plistURL(job.id).path])
        if result.status != 0 {
            try? FileManager.default.removeItem(at: plistURL(job.id))
            throw NSError(domain: "GitScheduler", code: 2, userInfo: [NSLocalizedDescriptionKey: "launchctl: \(result.output)"])
        }
    }

    static func remove(_ id: String) {
        try? FileManager.default.removeItem(at: plistURL(id))
        launchctl(["bootout", "\(domain)/\(label(id))"])
    }

    @discardableResult
    static func launchctl(_ args: [String]) -> (status: Int32, output: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = args
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do { try process.run() } catch { return (-1, error.localizedDescription) }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: data, as: UTF8.self))
    }
}

enum JobRunner {
    @discardableResult
    static func run(id: String, removeAgent: Bool = true) -> Int32 {
        defer { if removeAgent { LaunchAgent.remove(id) } }
        guard var job = JobStore.load(id) else { return 1 }
        let lock = repoLock(job.repoPath)
        defer { if lock >= 0 { close(lock) } }
        if let fresh = JobStore.load(id) { job = fresh }
        guard job.status == .scheduled else {
            JobStore.appendLog(id, tr("run.skipStatus", job.status.rawValue))
            return 0
        }
        job.status = .running
        JobStore.save(job)
        JobStore.appendLog(id, tr("run.start", job.repoName, job.branch))

        let finish: (Bool, String) -> Int32 = { success, summary in
            job.status = success ? .done : .failed
            job.result = summary
            JobStore.save(job)
            JobStore.appendLog(id, summary)
            notify(title: "Git Scheduler: \(job.repoName)", text: summary)
            return success ? 0 : 1
        }

        let current = Git.currentBranch(job.repoPath)
        guard current == job.branch else {
            return finish(false, tr("run.skipBranch", current, job.branch))
        }

        let add = Git.run(["add", "--"] + job.files, in: job.repoPath)
        JobStore.appendLog(id, "git add: \(add.output)")
        guard add.ok else { return finish(false, tr("run.addFailed")) }

        let commit = Git.run(["commit", "-m", job.message, "--"] + job.files, in: job.repoPath)
        JobStore.appendLog(id, "git commit:\n\(commit.output)")
        guard commit.ok else { return finish(false, tr("run.commitFailed")) }
        let hash = Git.run(["rev-parse", "--short", "HEAD"], in: job.repoPath).output

        guard job.push else { return finish(true, tr("run.committed", hash)) }

        let push = Git.run(["push", "origin", job.branch], in: job.repoPath)
        JobStore.appendLog(id, "git push:\n\(push.output)")
        guard push.ok else { return finish(false, tr("run.pushFailed", hash)) }
        return finish(true, tr("run.pushed", hash))
    }

    private static func repoLock(_ repo: String) -> Int32 {
        Paths.ensure()
        let key = repo.replacingOccurrences(of: "/", with: "_")
        let path = Paths.support.appendingPathComponent("repo\(key).lock").path
        let descriptor = Darwin.open(path, O_CREAT | O_RDWR, 0o644)
        if descriptor >= 0 { flock(descriptor, LOCK_EX) }
        return descriptor
    }

    static func notify(title: String, text: String) {
        let escape: (String) -> String = { $0.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", "display notification \"\(escape(text))\" with title \"\(escape(title))\""]
        try? process.run()
        process.waitUntilExit()
    }
}
