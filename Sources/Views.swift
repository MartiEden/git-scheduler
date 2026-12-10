import SwiftUI
import AppKit

enum AppSection: String, CaseIterable, Identifiable {
    case branch, commit, jobs, settings
    var id: String { rawValue }
    var title: String { tr("tab.\(rawValue)") }
}

struct ContentView: View {
    @EnvironmentObject var model: AppModel
    @ViewState private var section: AppSection = .commit

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $section) {
                ForEach(AppSection.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(12)

            Divider()

            Group {
                switch section {
                case .branch: BranchView()
                case .commit: CommitView()
                case .jobs: JobsView()
                case .settings: SettingsView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            Divider()

            HStack {
                Text(tr("footer.scheduled", model.jobs.filter { $0.status == .scheduled }.count))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button(tr("footer.quit")) { NSApp.terminate(nil) }
            }
            .padding(10)
        }
        .id(model.language)
        .environment(\.locale, model.language.locale)
    }
}

struct RepoPicker: View {
    @EnvironmentObject var model: AppModel
    @Binding var repo: String

    var body: some View {
        HStack {
            Picker(tr("repo.label"), selection: $repo) {
                Text("—").tag("")
                ForEach(model.repos, id: \.self) { Text(($0 as NSString).lastPathComponent).tag($0) }
            }
            Button {
                model.reloadRepos()
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .help(tr("repo.reload"))
        }
    }
}

struct OutputBox: View {
    let text: String

    var body: some View {
        if !text.isEmpty {
            ScrollView {
                Text(text)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(6)
            }
            .frame(maxHeight: 110)
            .background(Color(nsColor: .textBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 6))
        }
    }
}

struct ScrollBox<Content: View>: View {
    let height: CGFloat
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView(.vertical) {
            LazyVStack(alignment: .leading, spacing: 0) { content() }
        }
        .frame(height: height)
        .background(Color(nsColor: .textBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color(nsColor: .separatorColor)))
    }
}

struct Badge: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(.caption2)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(color.opacity(0.2))
            .foregroundStyle(color)
            .clipShape(Capsule())
    }
}

struct BranchView: View {
    @EnvironmentObject var model: AppModel
    @ViewState private var type: BranchType = .feature
    @ViewState private var key = ""
    @ViewState private var desc = ""
    @ViewState private var filter = ""
    @ViewState private var branches: [String] = []
    @ViewState private var base: String?
    @ViewState private var push = true
    @ViewState private var busy = false
    @ViewState private var dirty = 0
    @ViewState private var output = ""

    private var repo: String { model.selectedRepo }

    private var name: String {
        let clean: (String) -> String = {
            $0.trimmingCharacters(in: .whitespaces)
                .components(separatedBy: .whitespaces)
                .filter { !$0.isEmpty }
                .joined(separator: "-")
        }
        let tail = [clean(key), clean(desc)].filter { !$0.isEmpty }.joined(separator: "-")
        return tail.isEmpty ? "" : "\(type.rawValue)/\(tail)"
    }

    private var filtered: [String] {
        let query = filter.trimmingCharacters(in: .whitespaces)
        return query.isEmpty ? branches : branches.filter { $0.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        Form {
            RepoPicker(repo: $model.selectedRepo)
            Picker(tr("branch.type"), selection: $type) {
                ForEach(BranchType.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            TextField(tr("branch.ticket"), text: $key, prompt: Text("AC2-1014"))
            TextField(tr("branch.description"), text: $desc, prompt: Text("SM-accountSetup-applicantCenter-sexTooltip-remove-issue"))

            LabeledContent(tr("branch.from", filtered.count)) {
                HStack {
                    TextField("", text: $filter, prompt: Text(tr("branch.filter")))
                        .labelsHidden()
                    Button {
                        fetch()
                    } label: {
                        Image(systemName: "arrow.down.circle")
                    }
                    .help("git fetch origin")
                    .disabled(repo.isEmpty || busy)
                }
            }
            ScrollBox(height: 180) {
                if filtered.isEmpty {
                    Text(repo.isEmpty ? tr("repo.select") : tr("branch.none"))
                        .foregroundStyle(.secondary)
                        .padding(8)
                }
                ForEach(filtered, id: \.self) { item in
                    Text(item)
                        .font(.system(.callout, design: .monospaced))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(base == item ? Color.accentColor.opacity(0.25) : Color.clear)
                        .contentShape(Rectangle())
                        .onTapGesture { base = item }
                        .help(item)
                }
            }

            Toggle(tr("branch.push"), isOn: $push)

            LabeledContent(tr("branch.result")) {
                Text(name.isEmpty ? "—" : "\(name)  ←  \(base ?? "?")")
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
            }
            if dirty > 0 {
                Text(tr("branch.dirty", dirty))
                    .font(.caption)
                    .foregroundStyle(.orange)
            }

            HStack {
                Spacer()
                if busy { ProgressView().controlSize(.small) }
                Button(tr("branch.create")) { create() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(repo.isEmpty || name.isEmpty || base == nil || busy)
            }
            OutputBox(text: output)
        }
        .formStyle(.grouped)
        .onAppear { loadRepo() }
        .onChange(of: model.selectedRepo) { _ in loadRepo() }
    }

    private func loadRepo() {
        branches = []
        base = nil
        dirty = 0
        output = ""
        guard !repo.isEmpty else { return }
        let path = repo
        runInBackground({ (Git.remoteBranches(path), Git.changedFiles(path).count) }) { result in
            guard path == repo else { return }
            branches = result.0
            dirty = result.1
            let remembered = model.lastBase(for: path)
            if branches.contains(remembered) { base = remembered }
        }
    }

    private func fetch() {
        let path = repo
        busy = true
        runInBackground({ Git.run(["fetch", "origin", "--prune"], in: path) }) { result in
            busy = false
            output = result.ok ? "fetch: ok" : "fetch: \(result.output)"
            branches = Git.remoteBranches(path)
        }
    }

    private func create() {
        guard let from = base else { return }
        let path = repo
        let branchName = name
        let shouldPush = push
        busy = true
        output = ""
        runInBackground({ () -> String in
            var log: [String] = []
            let checkout = Git.run(["checkout", "-b", branchName, from, "--no-track"], in: path)
            log.append("$ git checkout -b \(branchName) \(from) --no-track\n\(checkout.output)")
            guard checkout.ok else { return log.joined(separator: "\n") }
            if shouldPush {
                let pushed = Git.run(["push", "-u", "origin", branchName], in: path)
                log.append("$ git push -u origin \(branchName)\n\(pushed.output)")
            }
            return log.joined(separator: "\n")
        }) { text in
            busy = false
            output = text
            model.rememberBase(from, for: path)
        }
    }
}

struct CommitDraft: Identifiable, Equatable {
    let id = UUID()
    var files: Set<String> = []
    var message = ""
    var date: Date
}

struct CommitView: View {
    @EnvironmentObject var model: AppModel
    @ViewState private var branch = ""
    @ViewState private var files: [ChangedFile] = []
    @ViewState private var drafts = [CommitDraft(date: CommitView.defaultDate())]
    @ViewState private var active = 0
    @ViewState private var push = true
    @ViewState private var output = ""

    private var repo: String { model.selectedRepo }

    static func defaultDate(after previous: Date? = nil) -> Date {
        if let previous { return previous.addingTimeInterval(3600) }
        let next = Date().addingTimeInterval(3600)
        let calendar = Calendar.current
        var parts = calendar.dateComponents([.year, .month, .day, .hour], from: next)
        parts.minute = 0
        return calendar.date(from: parts) ?? next
    }

    private var current: Binding<CommitDraft> {
        Binding(
            get: { drafts[min(active, drafts.count - 1)] },
            set: { drafts[min(active, drafts.count - 1)] = $0 }
        )
    }

    private var planned: [String: CommitJob] { model.scheduledFiles(in: repo) }

    private func owner(of path: String) -> Int? {
        drafts.firstIndex { $0.files.contains(path) }
    }

    private var problems: [String] {
        guard !repo.isEmpty, !branch.isEmpty else { return [] }
        return drafts.enumerated().compactMap { index, draft in
            var issues: [String] = []
            if draft.files.isEmpty { issues.append(tr("commit.issue.noFiles")) }
            if draft.message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { issues.append(tr("commit.issue.noMessage")) }
            if draft.date <= Date() { issues.append(tr("commit.issue.past")) }
            return issues.isEmpty ? nil : "#\(index + 1): \(issues.joined(separator: ", "))"
        }
    }

    private var canSchedule: Bool { !repo.isEmpty && !branch.isEmpty && problems.isEmpty }

    var body: some View {
        Form {
            RepoPicker(repo: $model.selectedRepo)
            LabeledContent(tr("commit.branch")) {
                Text(branch.isEmpty ? "—" : branch)
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
            }

            LabeledContent(tr("commit.commits")) {
                HStack {
                    Picker("", selection: $active) {
                        ForEach(drafts.indices, id: \.self) { Text("#\($0 + 1)").tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                    Button {
                        addDraft()
                    } label: {
                        Image(systemName: "plus")
                    }
                    .help(tr("commit.add"))
                    Button {
                        removeDraft()
                    } label: {
                        Image(systemName: "minus")
                    }
                    .help(tr("commit.remove"))
                    .disabled(drafts.count < 2)
                }
            }

            LabeledContent(tr("commit.files", active + 1, current.wrappedValue.files.count, files.count)) {
                HStack {
                    Button(tr("commit.allFree")) { selectFree() }
                    Button(tr("commit.none")) { current.wrappedValue.files = [] }
                    Button {
                        loadRepo()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                .disabled(repo.isEmpty)
            }
            ScrollBox(height: 170) {
                if files.isEmpty {
                    Text(repo.isEmpty ? tr("repo.select") : tr("commit.noChanges"))
                        .foregroundStyle(.secondary)
                        .padding(8)
                }
                ForEach(files) { file in
                    fileRow(file)
                }
            }

            TextField(tr("commit.message"), text: current.message, prompt: Text("AC2-1014: Added …"), axis: .vertical)
                .lineLimit(2...4)
            DatePicker(tr("commit.when"), selection: current.date, in: Date()..., displayedComponents: [.date, .hourAndMinute])
            Toggle(tr("commit.push"), isOn: $push)

            if drafts.count > 1 {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(drafts.enumerated()), id: \.element.id) { index, draft in
                        Text("#\(index + 1) · \(Formatters.full.string(from: draft.date)) · \(tr("files.count", draft.files.count)) · \(draft.message.isEmpty ? "—" : draft.message)")
                            .font(.caption)
                            .lineLimit(1)
                            .foregroundStyle(index == active ? .primary : .secondary)
                    }
                }
            }
            if !problems.isEmpty {
                Text(problems.joined(separator: "\n"))
                    .font(.caption)
                    .foregroundStyle(.orange)
            }

            HStack {
                Spacer()
                Button(drafts.count > 1 ? tr("commit.scheduleAll", drafts.count) : tr("commit.schedule")) { schedule() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canSchedule)
            }
            OutputBox(text: output)
        }
        .formStyle(.grouped)
        .onAppear { loadRepo() }
        .onChange(of: model.selectedRepo) { _ in loadRepo() }
    }

    private func fileRow(_ file: ChangedFile) -> some View {
        let job = planned[file.path]
        let ownerIndex = owner(of: file.path)
        return Toggle(isOn: Binding(
            get: { current.wrappedValue.files.contains(file.path) },
            set: { isOn in
                if isOn {
                    drafts.indices.forEach { drafts[$0].files.remove(file.path) }
                    current.wrappedValue.files.insert(file.path)
                } else {
                    current.wrappedValue.files.remove(file.path)
                }
            }
        )) {
            HStack(spacing: 8) {
                Text(file.code)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .frame(width: 22, alignment: .leading)
                Text(file.path)
                    .font(.system(.caption, design: .monospaced))
                    .lineLimit(1)
                    .truncationMode(.head)
                Spacer(minLength: 4)
                if let job {
                    Badge(text: tr("commit.inPlan", Formatters.full.string(from: job.date)), color: .orange)
                } else if let ownerIndex, ownerIndex != active {
                    Badge(text: "#\(ownerIndex + 1)", color: .blue)
                }
            }
        }
        .toggleStyle(.checkbox)
        .disabled(job != nil)
        .help(job.map { tr("commit.inJob", $0.message) } ?? file.path)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
    }

    private func addDraft() {
        drafts.append(CommitDraft(date: CommitView.defaultDate(after: drafts.map(\.date).max())))
        active = drafts.count - 1
    }

    private func removeDraft() {
        guard drafts.count > 1 else { return }
        drafts.remove(at: active)
        active = min(active, drafts.count - 1)
    }

    private func selectFree() {
        let busy = Set(planned.keys)
        files.map(\.path)
            .filter { !busy.contains($0) && (owner(of: $0) == nil || owner(of: $0) == active) }
            .forEach { current.wrappedValue.files.insert($0) }
    }

    private func loadRepo() {
        files = []
        branch = ""
        drafts.indices.forEach { drafts[$0].files = [] }
        guard !repo.isEmpty else { return }
        let path = repo
        runInBackground({ (Git.currentBranch(path), Git.changedFiles(path)) }) { result in
            guard path == repo else { return }
            branch = result.0
            files = result.1
        }
    }

    private func schedule() {
        let order = files.map(\.path)
        var lines: [String] = []
        var failed: [CommitDraft] = []
        for draft in drafts.sorted(by: { $0.date < $1.date }) {
            let job = CommitJob(
                id: UUID().uuidString.lowercased(),
                repoPath: repo,
                branch: branch,
                files: order.filter(draft.files.contains),
                message: draft.message.trimmingCharacters(in: .whitespacesAndNewlines),
                date: draft.date,
                push: push,
                status: .scheduled,
                result: nil
            )
            do {
                try model.schedule(job)
                lines.append(tr("commit.scheduled", Formatters.full.string(from: job.date), tr("files.count", job.files.count), job.message))
            } catch {
                lines.append(tr("commit.scheduleFailed", Formatters.full.string(from: job.date), error.localizedDescription))
                failed.append(draft)
            }
        }
        output = "\(repoName) [\(branch)]\n" + lines.joined(separator: "\n")
        drafts = failed.isEmpty ? [CommitDraft(date: CommitView.defaultDate())] : failed
        active = 0
    }

    private var repoName: String { (repo as NSString).lastPathComponent }
}

enum Formatters {
    static let full: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "dd.MM.yyyy HH:mm"
        return formatter
    }()
}

struct JobsView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            if model.jobs.isEmpty {
                Text(tr("jobs.empty"))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(model.jobs) { job in
                    JobRow(job: job)
                }
            }
            HStack {
                Button(tr("jobs.refresh")) { model.reloadJobs() }
                Spacer()
                Button(tr("jobs.clear")) { model.clearFinished() }
                    .disabled(!model.jobs.contains { $0.status != .scheduled && $0.status != .running })
            }
            .padding(10)
        }
    }
}

struct JobRow: View {
    @EnvironmentObject var model: AppModel
    let job: CommitJob

    private var color: Color {
        switch job.status {
        case .scheduled: return job.isOverdue ? .orange : .blue
        case .running: return .purple
        case .done: return .green
        case .failed: return .red
        case .cancelled: return .gray
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(Formatters.full.string(from: job.date)).bold()
                Text(job.isOverdue ? tr("status.overdue") : job.status.title)
                    .font(.caption)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(color.opacity(0.2))
                    .foregroundStyle(color)
                    .clipShape(Capsule())
                Spacer()
                Text("\(tr("files.count", job.files.count))\(job.push ? " + push" : "")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text("\(job.repoName) · \(job.branch)")
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(.secondary)
            Text(job.message)
                .font(.callout)
                .lineLimit(2)
                .textSelection(.enabled)
            if let result = job.result {
                Text(result)
                    .font(.caption)
                    .foregroundStyle(color)
            }
            HStack {
                if job.status == .scheduled {
                    Button(tr("jobs.runNow")) { model.runNow(job) }
                    Button(tr("jobs.cancel")) { model.cancel(job) }
                }
                Button(tr("jobs.log")) { model.openLog(job) }
                if job.status != .scheduled && job.status != .running {
                    Button(tr("jobs.delete")) { model.delete(job) }
                }
            }
            .controlSize(.small)
        }
        .padding(.vertical, 4)
    }
}

struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    @ViewState private var remote = ""
    @ViewState private var original = ""
    @ViewState private var output = ""
    @ViewState private var busy = false

    private var trimmedRemote: String { remote.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        Form {
            Picker(tr("settings.language"), selection: $model.language) {
                ForEach(Language.allCases) { Text($0.title).tag($0) }
            }
            LabeledContent(tr("settings.folder")) {
                HStack {
                    TextField("", text: $model.reposRoot)
                        .labelsHidden()
                    Button(tr("settings.choose")) { choose() }
                }
            }
            LabeledContent(tr("settings.found")) { Text("\(model.repos.count)") }

            Section(tr("settings.origin")) {
                RepoPicker(repo: $model.selectedRepo)
                TextField("origin", text: $remote, prompt: Text("ssh://git@bitbucket…/repo.git"))
                    .font(.system(.body, design: .monospaced))
                    .disabled(model.selectedRepo.isEmpty || busy)
                HStack {
                    Spacer()
                    if busy { ProgressView().controlSize(.small) }
                    Button(tr("settings.reset")) { remote = original }
                        .disabled(trimmedRemote == original || busy)
                    Button(tr("settings.save")) { saveRemote() }
                        .disabled(model.selectedRepo.isEmpty || trimmedRemote.isEmpty || trimmedRemote == original || busy)
                }
                OutputBox(text: output)
            }

            LabeledContent("git") { Text(Git.path).font(.system(.body, design: .monospaced)) }
            LabeledContent(tr("settings.data")) {
                Button(tr("settings.openFolder")) { NSWorkspace.shared.open(Paths.support) }
            }
            Text(tr("settings.note"))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
        .onAppear { loadRemote() }
        .onChange(of: model.selectedRepo) { _ in loadRemote() }
    }

    private func loadRemote() {
        remote = ""
        original = ""
        output = ""
        let path = model.selectedRepo
        guard !path.isEmpty else { return }
        runInBackground({ Git.remoteURL(path) }) { url in
            guard path == model.selectedRepo else { return }
            remote = url
            original = url
        }
    }

    private func saveRemote() {
        let path = model.selectedRepo
        let url = trimmedRemote
        busy = true
        runInBackground({ (Git.setRemoteURL(url, in: path), Git.remoteURL(path)) }) { result in
            busy = false
            guard path == model.selectedRepo else { return }
            output = result.0.ok ? "origin → \(result.1)" : tr("settings.error", result.0.output)
            original = result.1
            remote = result.1
        }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK, let url = panel.url {
            model.reposRoot = url.path
        }
    }
}
