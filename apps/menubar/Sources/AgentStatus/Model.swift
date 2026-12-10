import AppKit
import SwiftUI

/// How much a ticket, project, or the whole menu bar needs the developer.
/// Ordered so the most urgent wins when combined.
enum Health: Int, Comparable {
    case grey, green, amber, red

    static func < (lhs: Health, rhs: Health) -> Bool { lhs.rawValue < rhs.rawValue }

    var nsColor: NSColor {
        switch self {
        case .grey: return .systemGray
        case .green: return .systemGreen
        case .amber: return .systemOrange
        case .red: return .systemRed
        }
    }

    var color: Color { Color(nsColor: nsColor) }
}

enum WorkerProcess {
    case running
    case exited // pid file left behind; the orchestrator hasn't reaped it yet
    case none
}

/// An estimate of how far through the ticket-workflow phases a worker is.
struct StageProgress {
    var phase: Int // 1–8; 9 once the PR is open
    var fraction: Double
    var stage: String
    var phaseStarted: Date? = nil
    var slices: Int? = nil // the plan's slice count, once Phase 5 has begun

    /// Where Phase 5's slices sit on the bar, as fractions of its length.
    static let slicesStart = 0.15
    static let slicesEnd = 0.70
}

struct TicketState: Identifiable {
    let id: String // project path + ticket, unique across projects
    let ticket: String
    var title: String?
    var url: URL?
    var prURL: URL?
    var worktree: URL?
    var label: String?
    var status: String?
    var process: WorkerProcess
    var summary: String? // latest progress line, without its time
    var lastActivity: Date?
    var recentLines: [String]
    var progress: StageProgress?
    var health: Health
    var reason: String
}

struct ProjectState: Identifiable {
    let id: String // project state dir path
    var name: String
    var url: URL?
    var loop: String?
    var pausedUntil: Date?
    var maxWorkers: Int?
    var statusUpdated: Date?
    var stale: Bool
    var tickets: [TicketState]

    var running: Int { tickets.filter { $0.process == .running }.count }

    var health: Health {
        max(stale ? .amber : .grey, tickets.map(\.health).max() ?? .grey)
    }
}

/// Everything the panel shows.
struct Overview {
    var projects: [ProjectState] = []
    var doneToday: [FinishedTicket] = []
}

/// A ticket the orchestrator finished with today, moved to QA or Done.
struct FinishedTicket: Identifiable {
    let id: String // its state folder
    let ticket: String
    let project: String
    var title: String?
    var url: URL?
    var prURL: URL?
    var status: String
    var finishedAt: Date
}

/// What a ticket's agent is up to, shown as its animated character.
enum AgentMood {
    case idle // queued, stopped or waiting for the orchestrator
    case reading // intake and investigation
    case planning // planning and posting the plan
    case building // the TDD slices and wrap-up
    case checking // the quality gate and correctness check
    case asking // parked on a plan to approve or a question
    case celebrating // PR open, waiting for review
    case stuck // quality gate failed or agent error
    case sleeping // quiet for a while
}

extension TicketState {
    var mood: AgentMood {
        switch reason {
        case "Agent error", "Quality gate failed": return .stuck
        case "PR to review": return .celebrating
        default: break
        }
        switch health {
        case .red: return .asking
        case .amber: return .sleeping
        case .grey: return .idle
        case .green:
            switch progress?.phase ?? 0 {
            case 1, 2: return .reading
            case 3, 4: return .planning
            case 6, 7: return .checking
            default: return .building
            }
        }
    }
}
