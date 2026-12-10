import SwiftUI
import AppKit

@main
enum Entry {
    static func main() {
        let args = CommandLine.arguments
        if let index = args.firstIndex(of: "--run-job"), index + 1 < args.count {
            exit(JobRunner.run(id: args[index + 1]))
        }
        guard SingleInstance.acquire() else {
            SingleInstance.showAlreadyRunning()
            exit(0)
        }
        GitSchedulerApp.main()
    }
}

enum SingleInstance {
    private static var descriptor: Int32 = -1

    static func acquire() -> Bool {
        Paths.ensure()
        let lockPath = Paths.support.appendingPathComponent("app.lock").path
        descriptor = Darwin.open(lockPath, O_CREAT | O_RDWR, 0o644)
        guard descriptor >= 0 else { return true }
        return flock(descriptor, LOCK_EX | LOCK_NB) == 0
    }

    static func showAlreadyRunning() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = tr("app.running.title")
        alert.informativeText = tr("app.running.text")
        alert.alertStyle = .informational
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }
}

struct GitSchedulerApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        Window("Git Scheduler", id: "main") {
            ContentView()
                .environmentObject(model)
                .frame(minWidth: 600, minHeight: 640)
        }
        .defaultSize(width: 600, height: 700)

        MenuBarExtra {
            ContentView()
                .environmentObject(model)
                .frame(width: 600, height: 640)
        } label: {
            Image(systemName: model.hasScheduled ? "clock.badge.checkmark" : "clock.arrow.circlepath")
        }
        .menuBarExtraStyle(.window)
    }
}

enum BranchType: String, CaseIterable, Identifiable {
    case feature, bugfix, hotfix, prerelease
    var id: String { rawValue }
}

final class AppModel: ObservableObject {
    @Published var repos: [String] = []
    @Published var jobs: [CommitJob] = []
    @Published var reposRoot: String = UserDefaults.standard.string(forKey: "reposRoot") ?? "~/Documents/REPS/BITBUCKET" {
        didSet {
            UserDefaults.standard.set(reposRoot, forKey: "reposRoot")
            reloadRepos()
        }
    }
    @Published var language: Language = Language.selected {
        didSet { UserDefaults.standard.set(language.rawValue, forKey: Language.storageKey) }
    }
    @Published var selectedRepo: String = UserDefaults.standard.string(forKey: "selectedRepo") ?? "" {
        didSet { UserDefaults.standard.set(selectedRepo, forKey: "selectedRepo") }
    }

    private var timer: Timer?

    var hasScheduled: Bool { jobs.contains { $0.status == .scheduled } }

    init() {
        Paths.ensure()
        reloadRepos()
        reloadJobs()
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            self?.reloadJobs()
        }
    }

    func reloadRepos() {
        repos = Git.repos(in: reposRoot)
        if !selectedRepo.isEmpty && !repos.contains(selectedRepo) { selectedRepo = "" }
    }

    func scheduledFiles(in repo: String) -> [String: CommitJob] {
        jobs.filter { $0.status == .scheduled && $0.repoPath == repo }
            .reduce(into: [:]) { result, job in job.files.forEach { result[$0] = job } }
    }

    func reloadJobs() {
        let loaded = JobStore.loadAll()
        if loaded != jobs { jobs = loaded }
    }

    func schedule(_ job: CommitJob) throws {
        JobStore.save(job)
        do {
            try LaunchAgent.install(job)
        } catch {
            JobStore.delete(job.id)
            throw error
        }
        reloadJobs()
    }

    func cancel(_ job: CommitJob) {
        LaunchAgent.remove(job.id)
        var updated = job
        updated.status = .cancelled
        JobStore.save(updated)
        reloadJobs()
    }

    func runNow(_ job: CommitJob) {
        DispatchQueue.global(qos: .userInitiated).async {
            JobRunner.run(id: job.id, removeAgent: true)
            DispatchQueue.main.async { self.reloadJobs() }
        }
    }

    func delete(_ job: CommitJob) {
        LaunchAgent.remove(job.id)
        JobStore.delete(job.id)
        reloadJobs()
    }

    func clearFinished() {
        jobs.filter { $0.status != .scheduled && $0.status != .running }.forEach { JobStore.delete($0.id) }
        reloadJobs()
    }

    func openLog(_ job: CommitJob) {
        let url = JobStore.logURL(job.id)
        if !FileManager.default.fileExists(atPath: url.path) {
            JobStore.appendLog(job.id, tr("log.empty"))
        }
        NSWorkspace.shared.open(url)
    }

    func lastBase(for repo: String) -> String {
        UserDefaults.standard.string(forKey: "base.\(repo)") ?? ""
    }

    func rememberBase(_ base: String, for repo: String) {
        UserDefaults.standard.set(base, forKey: "base.\(repo)")
    }
}

func runInBackground<T>(_ work: @escaping () -> T, then: @escaping (T) -> Void) {
    DispatchQueue.global(qos: .userInitiated).async {
        let value = work()
        DispatchQueue.main.async { then(value) }
    }
}

typealias ViewState = SwiftUI.State
