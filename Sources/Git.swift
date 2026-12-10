import Foundation

struct GitResult {
    let status: Int32
    let output: String
    var ok: Bool { status == 0 }
}

struct ChangedFile: Identifiable, Hashable {
    let code: String
    let path: String
    var id: String { path }
}

enum Git {
    static let path: String = {
        let candidates = ["/opt/homebrew/bin/git", "/usr/local/bin/git", "/usr/bin/git"]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) } ?? "/usr/bin/git"
    }()

    @discardableResult
    static func run(_ args: [String], in dir: String, trim: Bool = true) -> GitResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = args
        process.currentDirectoryURL = URL(fileURLWithPath: dir)
        var env = ProcessInfo.processInfo.environment
        env["GIT_TERMINAL_PROMPT"] = "0"
        process.environment = env
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do {
            try process.run()
        } catch {
            return GitResult(status: -1, output: error.localizedDescription)
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let text = String(decoding: data, as: UTF8.self)
        let output = trim ? text.trimmingCharacters(in: .whitespacesAndNewlines) : text
        return GitResult(status: process.terminationStatus, output: output)
    }

    static func repos(in root: String) -> [String] {
        let fm = FileManager.default
        let rootPath = (root as NSString).expandingTildeInPath
        guard let items = try? fm.contentsOfDirectory(atPath: rootPath) else { return [] }
        return items
            .map { (rootPath as NSString).appendingPathComponent($0) }
            .filter { fm.fileExists(atPath: ($0 as NSString).appendingPathComponent(".git")) }
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    static func currentBranch(_ repo: String) -> String {
        run(["branch", "--show-current"], in: repo).output
    }

    static func changedFiles(_ repo: String) -> [ChangedFile] {
        let raw = run(["status", "--porcelain=v1", "-z", "--untracked-files=all"], in: repo, trim: false).output
        let parts = raw.split(separator: "\0", omittingEmptySubsequences: true).map(String.init)
        var files: [ChangedFile] = []
        var index = 0
        while index < parts.count {
            let entry = parts[index]
            index += 1
            guard entry.count > 3 else { continue }
            let code = String(entry.prefix(2))
            let filePath = String(entry.dropFirst(3))
            files.append(ChangedFile(code: code.trimmingCharacters(in: .whitespaces), path: filePath))
            if code.hasPrefix("R") || code.hasPrefix("C") { index += 1 }
        }
        return files
    }

    static func remoteURL(_ repo: String) -> String {
        let result = run(["remote", "get-url", "origin"], in: repo)
        return result.ok ? result.output : ""
    }

    static func setRemoteURL(_ url: String, in repo: String) -> GitResult {
        let verb = remoteURL(repo).isEmpty ? "add" : "set-url"
        return run(["remote", verb, "origin", url], in: repo)
    }

    static func remoteBranches(_ repo: String) -> [String] {
        run(["for-each-ref", "--format=%(refname:short)", "refs/remotes/origin"], in: repo).output
            .split(separator: "\n")
            .map(String.init)
            .filter { $0 != "origin/HEAD" && $0 != "origin" }
    }
}
