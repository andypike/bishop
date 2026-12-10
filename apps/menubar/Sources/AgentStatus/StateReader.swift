import Foundation

/// The orchestrator's status.json, written every tick (see the orchestrate skill).
struct StatusFile: Decodable {
    struct Ticket: Decodable {
        let id: String
        let title: String?
        let url: String?
        let status: String?
        let label: String?
        let pr_url: String?
        let worktree: String?
    }

    let project: String?
    let project_url: String?
    let loop: String?
    let paused_until: String?
    let max_workers: Int?
    let tickets: [Ticket]?
}

/// Builds the view of every project and ticket from the files under ~/.bishop/projects,
/// one folder per Linear project.
/// Read-only: it never writes a file or calls Linear.
enum StateReader {
    static let quietAfter: TimeInterval = 20 * 60
    static let staleAfter: TimeInterval = 15 * 60
    static let abandonedAfter: TimeInterval = 24 * 60 * 60

    static let parkedReasons = [
        "agent:awaiting-approval": "Plan to approve",
        "agent:needs-input": "Question to answer",
        "agent:gate-failed": "Quality gate failed",
        "agent:error": "Agent error",
        "agent:pr-open": "PR to review",
    ]

    static let finishedStatuses: Set<String> = ["QA", "Done", "Canceled"]

    static func read(root: URL, now: Date = Date()) -> Overview {
        var projects: [ProjectState] = []
        var doneToday: [FinishedTicket] = []
        for dir in subdirectories(of: root.appendingPathComponent("projects")) {
            let (project, done) = readProject(dir, now: now)
            if let project { projects.append(project) }
            doneToday += done
        }
        return Overview(
            projects: projects.sorted {
                $0.health != $1.health ? $0.health > $1.health : $0.name < $1.name
            },
            doneToday: doneToday.sorted { $0.finishedAt > $1.finishedAt })
    }

    /// The project, if it has tickets or a live orchestrator, and the tickets
    /// it finished today.
    static func readProject(_ dir: URL, now: Date) -> (ProjectState?, [FinishedTicket]) {
        let statusURL = dir.appendingPathComponent("status.json")
        let status = (try? Data(contentsOf: statusURL))
            .flatMap { try? JSONDecoder().decode(StatusFile.self, from: $0) }
        let statusUpdated = status == nil ? nil : modified(statusURL)

        var entries: [String: StatusFile.Ticket] = [:]
        for ticket in status?.tickets ?? [] { entries[ticket.id] = ticket }

        let ticketDirs = subdirectories(of: dir).filter { ticketDir in
            ["progress.md", "pid", "worker.md"].contains {
                FileManager.default.fileExists(atPath: ticketDir.appendingPathComponent($0).path)
            }
        }
        let ids = Set(ticketDirs.map(\.lastPathComponent)).union(entries.keys)

        // Ticket links come from status.json; for tickets it doesn't cover
        // (an orchestrator that predates it), build them from the workspace.
        let needsWorkspace = ids.contains { entries[$0]?.url == nil }
        let workspace = needsWorkspace ? linearWorkspace(in: ticketDirs) : nil

        let projectName = status?.project ?? dir.lastPathComponent
        var tickets: [TicketState] = []
        var doneToday: [FinishedTicket] = []
        for id in ids {
            let ticketDir = dir.appendingPathComponent(id)
            guard var ticket = readTicket(
                id, dir: ticketDir, entry: entries[id],
                statusUpdated: statusUpdated, hasStatusFile: status != nil, projectID: dir.path, now: now)
            else {
                if let done = readFinished(id, dir: ticketDir, entry: entries[id], project: projectName, now: now) {
                    doneToday.append(done)
                }
                continue
            }
            if ticket.url == nil, let workspace {
                ticket.url = URL(string: workspace + "issue/" + id)
            }
            tickets.append(ticket)
        }
        tickets.sort {
            $0.health != $1.health
                ? $0.health > $1.health
                : $0.ticket.localizedStandardCompare($1.ticket) == .orderedAscending
        }

        let age = statusUpdated.map { now.timeIntervalSince($0) }
        let stale = status?.loop == "running" && age.map { $0 > staleAfter && $0 < abandonedAfter } == true
        let active = (status?.loop == "running" || status?.loop == "paused") && age.map { $0 < abandonedAfter } == true
        guard !tickets.isEmpty || active else { return (nil, doneToday) }

        let project = ProjectState(
            id: dir.path,
            name: projectName,
            url: status?.project_url.flatMap(URL.init(string:)),
            loop: status?.loop,
            pausedUntil: status?.paused_until.flatMap { ISO8601DateFormatter().date(from: $0) },
            maxWorkers: status?.max_workers,
            statusUpdated: statusUpdated,
            stale: stale,
            tickets: tickets)
        return (project, doneToday)
    }

    /// A ticket the orchestrator finished with today: cleaned up into QA or
    /// Done, or listed in status.json with one of those statuses.
    static func readFinished(
        _ ticket: String, dir: URL, entry: StatusFile.Ticket?, project: String, now: Date
    ) -> FinishedTicket? {
        let progressURL = dir.appendingPathComponent("progress.md")
        guard let text = try? String(contentsOf: progressURL, encoding: .utf8),
            let finishedAt = modified(progressURL),
            Calendar.current.isDate(finishedAt, inSameDayAs: now)
        else { return nil }
        let lines = text.split(separator: "\n").map(String.init)

        let cleanedUp = lines.last.flatMap { match(#"· Cleaned up · (.+)$"#, in: $0)?.first }
        guard let status = entry?.status ?? cleanedUp, ["QA", "Done"].contains(status) else { return nil }

        let prBody = (try? String(contentsOf: dir.appendingPathComponent("pr-body.md"), encoding: .utf8)) ?? ""
        let issueLink = match(#"(https://linear\.app/[\w-]+/issue/[\w-]+)/?([\w-]*)"#, in: prBody)
        let slugTitle = issueLink.flatMap { $0.count > 1 && !$0[1].isEmpty ? $0[1] : nil }
            .map { $0.replacingOccurrences(of: "-", with: " ") }
            .map { $0.prefix(1).uppercased() + $0.dropFirst() }

        return FinishedTicket(
            id: dir.path,
            ticket: ticket,
            project: project,
            title: entry?.title ?? slugTitle,
            url: entry?.url.flatMap(URL.init(string:)) ?? issueLink.flatMap { URL(string: $0[0]) },
            prURL: entry?.pr_url.flatMap(URL.init(string:)) ?? loggedPR(lines),
            status: status,
            finishedAt: finishedAt)
    }

    static func readTicket(
        _ ticket: String, dir: URL, entry: StatusFile.Ticket?, statusUpdated: Date?,
        hasStatusFile: Bool, projectID: String, now: Date
    ) -> TicketState? {
        let progressURL = dir.appendingPathComponent("progress.md")
        let lines = ((try? String(contentsOf: progressURL, encoding: .utf8)) ?? "")
            .split(separator: "\n").map(String.init)
        let lastActivity = lines.isEmpty ? nil : modified(progressURL)
        let process = processState(dir.appendingPathComponent("pid"))
        let last = lines.last

        // Hide what the orchestrator has finished with.
        if process == .none {
            if let entry {
                if entry.label == nil && finishedStatuses.contains(entry.status ?? "") { return nil }
            } else if hasStatusFile || last == nil || last?.contains("· Cleaned up") == true {
                // Not tracked by the orchestrator, or from before progress logs.
                return nil
            }
        }

        // The current claim's lines: a Rejected ticket claimed again starts over.
        let start = lines.lastIndex { $0.contains("· Claimed") } ?? 0
        let run = Array(lines[start...])

        let (health, assessed) = assess(
            process: process, label: entry?.label, status: entry?.status, last: last,
            lastActivity: lastActivity, statusUpdated: statusUpdated, now: now)
        let reason = lines.isEmpty && process == .running ? "Starting" : assessed

        return TicketState(
            id: projectID + "/" + ticket,
            ticket: ticket,
            title: entry?.title,
            url: entry?.url.flatMap(URL.init(string:)),
            prURL: entry?.pr_url.flatMap(URL.init(string:)) ?? loggedPR(run),
            worktree: entry?.worktree.map { URL(fileURLWithPath: $0) },
            label: entry?.label,
            status: entry?.status,
            process: process,
            summary: last.map(withoutTime),
            lastActivity: lastActivity,
            recentLines: Array(run.suffix(5)),
            progress: progress(run, lastActivity: lastActivity),
            health: health,
            reason: reason)
    }

    static func assess(
        process: WorkerProcess, label: String?, status: String?, last: String?,
        lastActivity: Date?, statusUpdated: Date?, now: Date
    ) -> (Health, String) {
        if process == .running {
            guard let lastActivity else { return (.green, "Working") }
            let idle = now.timeIntervalSince(lastActivity)
            return idle > quietAfter ? (.amber, "Quiet for \(ago(idle))") : (.green, "Working")
        }

        // A worker that parked or opened its PR since the orchestrator's last
        // tick: trust its own log until the next status.json catches up.
        let logIsNewer = lastActivity.map { activity in statusUpdated.map { activity > $0 } ?? true } ?? false
        if logIsNewer, let last {
            if last.contains("· Parked ·") {
                let parkedLabel = last.components(separatedBy: " · ").first { $0.hasPrefix("agent:") }
                return (.red, parkedLabel.flatMap { parkedReasons[$0] } ?? "Needs you")
            }
            if last.contains("· PR opened") || last.contains("Merge conflicts · resolved") {
                return (.red, "PR to review")
            }
        }

        if let label, let reason = parkedReasons[label], !finishedStatuses.contains(status ?? "") {
            return (.red, reason)
        }

        switch label {
        case "agent:claimable": return (.grey, "Queued")
        case "agent:plan-approved", "agent:answered": return (.grey, "Resuming next tick")
        default: break
        }
        if process == .exited { return (.grey, "Stopped — waiting for the orchestrator") }
        return (.grey, status ?? "Idle")
    }

    /// Phases 1–4 fill the first 15%, the slices of Phase 5 the next 55%,
    /// and the quality gate, correctness check and wrap-up the rest.
    static func progress(_ run: [String], lastActivity: Date? = nil) -> StageProgress? {
        if run.contains(where: { $0.contains("· PR opened") }) {
            return StageProgress(phase: 9, fraction: 1, stage: "PR opened")
        }
        guard let phaseLine = run.last(where: { match(#"Phase (\d)"#, in: $0) != nil }),
            let phase = match(#"Phase (\d)"#, in: phaseLine).flatMap({ Int($0[0]) })
        else { return nil }
        var result = stage(run, phase: phase)
        result.phaseStarted = phaseStart(run, phase: phase, lastActivity: lastActivity)
        if phase >= 5, let total = sliceNumbers(run)?.total, total > 1 { result.slices = total }
        return result
    }

    static func stage(_ run: [String], phase: Int) -> StageProgress {
        switch phase {
        case 1...4:
            let fractions = [1: 0.02, 2: 0.05, 3: 0.10, 4: 0.14]
            return StageProgress(phase: phase, fraction: fractions[phase]!, stage: "Phase \(phase) · \(phaseNames[phase]!)")
        case 5:
            guard let (slice, total, committed) = sliceNumbers(run)
            else { return StageProgress(phase: 5, fraction: 0.15, stage: "Phase 5 · Implementation") }
            let done = committed ? slice : slice - 1
            return StageProgress(
                phase: 5, fraction: StageProgress.slicesStart
                    + (StageProgress.slicesEnd - StageProgress.slicesStart) * Double(min(done, total)) / Double(total),
                stage: "Phase 5 · slice \(slice)/\(total)")
        default:
            let fractions = [6: 0.75, 7: 0.92, 8: 0.97]
            return StageProgress(
                phase: phase, fraction: fractions[phase] ?? 0.97, stage: "Phase \(phase) · \(phaseNames[phase] ?? "")")
        }
    }

    /// The latest "slice n/total" line's numbers, and whether it says the slice is committed.
    static func sliceNumbers(_ run: [String]) -> (slice: Int, total: Int, committed: Bool)? {
        guard let line = run.last(where: { match(#"slice (\d+)/(\d+)"#, in: $0) != nil }),
            let numbers = match(#"slice (\d+)/(\d+)"#, in: line),
            let slice = Int(numbers[0]), let total = Int(numbers[1]), total > 0
        else { return nil }
        return (slice, total, line.contains("committed"))
    }

    /// When the current phase began: the time on its first line since the
    /// last line of another phase. Lines carry only "HH:MM", so the day is
    /// taken from the log's last change, a day earlier if that would be later.
    static func phaseStart(_ run: [String], phase: Int, lastActivity: Date?) -> Date? {
        guard let lastActivity else { return nil }
        let phases = run.map { match(#"Phase (\d)"#, in: $0).flatMap { Int($0[0]) } }
        let afterOther = (phases.lastIndex { $0 != nil && $0 != phase } ?? -1) + 1
        guard let first = phases[afterOther...].firstIndex(of: phase),
            let time = match(#"^(\d{1,2}):(\d{2})"#, in: run[first]),
            let hour = Int(time[0]), let minute = Int(time[1]),
            var start = Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: lastActivity)
        else { return nil }
        if start > lastActivity.addingTimeInterval(60) {
            start = Calendar.current.date(byAdding: .day, value: -1, to: start) ?? start
        }
        return start
    }

    static let phaseNames = [
        1: "Intake", 2: "Investigation", 3: "Planning", 4: "Plan posted",
        5: "Implementation", 6: "Quality gate", 7: "Correctness check", 8: "Wrap-up",
    ]

    // MARK: - Helpers

    /// "https://linear.app/<workspace>/", from the first Linear link in a
    /// worker's PR body (which links its ticket).
    static func linearWorkspace(in ticketDirs: [URL]) -> String? {
        for dir in ticketDirs {
            guard let body = try? String(contentsOf: dir.appendingPathComponent("pr-body.md"), encoding: .utf8),
                let slug = match(#"https://linear\.app/([A-Za-z0-9_-]+)/"#, in: body)?.first
            else { continue }
            return "https://linear.app/\(slug)/"
        }
        return nil
    }

    /// The PR URL from the worker's `PR opened · <url>` line, before the
    /// orchestrator's status.json has caught up.
    static func loggedPR(_ run: [String]) -> URL? {
        guard let line = run.last(where: { $0.contains("· PR opened") }),
            let link = match(#"(https?://\S+)"#, in: line)?.first
        else { return nil }
        return URL(string: link)
    }

    static func withoutTime(_ line: String) -> String {
        guard let range = line.range(of: " · ") else { return line }
        return String(line[range.upperBound...])
    }

    static func ago(_ seconds: TimeInterval) -> String {
        let s = Int(max(0, seconds))
        if s < 60 { return "\(s)s" }
        if s < 3600 { return "\(s / 60)m" }
        if s < 86400 { return "\(s / 3600)h \(s % 3600 / 60)m" }
        return "\(s / 86400)d"
    }

    static func match(_ pattern: String, in text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern),
            let result = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text))
        else { return nil }
        return (1..<result.numberOfRanges).compactMap {
            Range(result.range(at: $0), in: text).map { String(text[$0]) }
        }
    }

    static func processState(_ pidFile: URL) -> WorkerProcess {
        guard let text = try? String(contentsOf: pidFile, encoding: .utf8) else { return .none }
        guard let pid = Int32(text.trimmingCharacters(in: .whitespacesAndNewlines)) else { return .exited }
        return kill(pid, 0) == 0 || errno == EPERM ? .running : .exited
    }

    static func modified(_ url: URL) -> Date? {
        try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
    }

    static func subdirectories(of url: URL) -> [URL] {
        let contents = (try? FileManager.default.contentsOfDirectory(
            at: url, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])) ?? []
        return contents.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
    }
}
