import AppKit
import ServiceManagement
import SwiftUI

struct PanelView: View {
    @EnvironmentObject private var store: Store
    @State private var expanded: Set<String> = []
    @State private var listHeight: CGFloat = 0

    static let width: CGFloat = 580

    /// As tall as the content, up to most of the screen; scrolls beyond that.
    private var maxListHeight: CGFloat {
        let screen = NSScreen.main?.visibleFrame.height ?? 900
        return max(320, min(screen - 140, 860))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            if store.projects.isEmpty {
                EmptyStateView()
            } else {
                // A fixed height, measured from the list: the menu bar window
                // sizes itself to it, and the list scrolls only past the cap.
                ScrollView {
                    projectList
                        .background(GeometryReader { proxy in
                            Color.clear.preference(key: ListHeightKey.self, value: proxy.size.height)
                        })
                }
                .frame(height: listHeight > 0 ? min(listHeight, maxListHeight) : nil)
                .onPreferenceChange(ListHeightKey.self) { listHeight = $0 }
            }
            Divider()
            FooterView()
        }
        .frame(width: Self.width)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text("Agents").font(.title3.weight(.semibold))
            Spacer()
            if store.needsYou > 0 {
                CountChip(text: "\(store.needsYou) need\(store.needsYou == 1 ? "s" : "") you", color: Health.red.color)
            }
            if store.running > 0 {
                CountChip(text: "\(store.running) running", color: Health.green.color)
            }
            if store.needsYou == 0 && store.running == 0 {
                CountChip(text: "All quiet", color: .secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var projectList: some View {
        VStack(alignment: .leading, spacing: 18) {
            ForEach(store.projects) { project in
                ProjectSection(project: project, now: store.updated, expanded: $expanded)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 14)
    }
}

private struct ListHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

struct CountChip: View {
    let text: String
    let color: Color

    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(text)
        }
        .font(.caption.weight(.medium))
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Capsule().fill(color.opacity(0.12)))
    }
}

struct EmptyStateView: View {
    var body: some View {
        VStack(spacing: 8) {
            AgentCharacter(mood: .sleeping, tint: Health.grey.color, size: 52)
            Text("No agents working").font(.headline)
            Text("Tickets show up here once an orchestrator claims them.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
    }
}

struct ProjectSection: View {
    let project: ProjectState
    let now: Date
    @Binding var expanded: Set<String>

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                projectName
                Spacer()
                HStack(spacing: 5) {
                    Circle().fill(loopColor).frame(width: 6, height: 6)
                    Text(loopText)
                }
                .font(.caption)
                .foregroundStyle(project.stale ? Health.amber.color : .secondary)
            }
            .padding(.horizontal, 4)

            if project.tickets.isEmpty {
                Text("No agents working.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
            ForEach(project.tickets) { ticket in
                TicketRow(ticket: ticket, now: now, isExpanded: expanded.contains(ticket.id)) {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        if expanded.contains(ticket.id) {
                            expanded.remove(ticket.id)
                        } else {
                            expanded.insert(ticket.id)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder private var projectName: some View {
        let label = Text(project.name.uppercased())
            .font(.caption.weight(.semibold))
            .tracking(0.6)
            .foregroundStyle(.secondary)
        if let url = project.url {
            Button { NSWorkspace.shared.open(url) } label: {
                HStack(spacing: 3) {
                    label
                    Image(systemName: "arrow.up.right").font(.caption2.weight(.semibold)).foregroundStyle(.tertiary)
                }
            }
            .buttonStyle(.plain)
            .pointingHandCursor()
            .help("Open the project in Linear")
        } else {
            label
        }
    }

    private var loopColor: Color {
        if project.stale { return Health.amber.color }
        switch project.loop {
        case "running": return Health.green.color
        case "paused": return Health.amber.color
        default: return Health.grey.color
        }
    }

    private var loopText: String {
        let running = "running \(project.running)/\(project.maxWorkers.map(String.init) ?? "?")"
        let age = project.statusUpdated.map { StateReader.ago(now.timeIntervalSince($0)) }
        switch project.loop {
        case "paused":
            let until = project.pausedUntil.map { $0.formatted(date: .omitted, time: .shortened) } ?? "?"
            return "Usage limit — paused until \(until)"
        case "finished":
            return "Finished"
        case "running" where project.stale:
            return "No tick for \(age ?? "a while")"
        case "running":
            return "\(running) · ticked \(age ?? "?") ago"
        default:
            return running
        }
    }
}

struct TicketRow: View {
    let ticket: TicketState
    let now: Date
    let isExpanded: Bool
    let toggle: () -> Void

    @State private var hovering = false

    private var urgent: Bool { ticket.health == .red || ticket.health == .amber }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            AgentCharacter(mood: ticket.mood, tint: ticket.health.color, seed: seed, size: 42)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 6) {
                titleLine
                statusLine
                if let summary {
                    Text(summary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(isExpanded ? nil : 2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                actions
                if isExpanded { details }
            }
        }
        .padding(12)
        .background(card)
        .contentShape(Rectangle())
        .onTapGesture(perform: toggle)
        .onHover { hovering = $0 }
    }

    private var card: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return shape
            .fill(urgent ? ticket.health.color.opacity(hovering ? 0.12 : 0.08) : Color.primary.opacity(hovering ? 0.07 : 0.04))
            .overlay(shape.strokeBorder(urgent ? ticket.health.color.opacity(0.3) : Color.primary.opacity(0.06)))
    }

    private var titleLine: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(ticket.ticket)
                .font(.system(.caption, design: .monospaced).weight(.semibold))
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(RoundedRectangle(cornerRadius: 4).fill(Color.primary.opacity(0.08)))
            Text(ticket.title ?? "Untitled")
                .font(.body.weight(.medium))
                .lineLimit(isExpanded ? nil : 2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            if let activity = ticket.lastActivity {
                Text(StateReader.ago(now.timeIntervalSince(activity)))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .help("Last progress logged")
            }
            Image(systemName: "chevron.down")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.tertiary)
                .rotationEffect(.degrees(isExpanded ? 180 : 0))
        }
    }

    private var statusLine: some View {
        HStack(spacing: 10) {
            Text(ticket.reason)
                .font(.caption.weight(.semibold))
                .foregroundStyle(ticket.health == .grey ? Color.secondary : ticket.health.color)
            if let progress = ticket.progress {
                Text(progress.stage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 8)
                ProgressBar(fraction: progress.fraction, color: ticket.health == .grey ? .accentColor : ticket.health.color)
                    .frame(width: 140)
                    .help("\(Int(progress.fraction * 100))% — an estimate from the phase and slice")
            }
        }
    }

    /// Buttons that open the ticket, its PR and its worktree. The one that
    /// answers why the ticket needs you is filled in.
    private var actions: some View {
        HStack(spacing: 8) {
            if let url = ticket.url {
                Button { NSWorkspace.shared.open(url) } label: {
                    Label("Linear", systemImage: "arrow.up.right.square")
                }
                .buttonStyle(PillButtonStyle(prominent: ticket.health == .red && ticket.reason != "PR to review"))
                .help("Open \(ticket.ticket) in Linear")
            }
            if let pr = ticket.prURL {
                Button { NSWorkspace.shared.open(pr) } label: {
                    Label(prLabel(pr), systemImage: "arrow.triangle.pull")
                }
                .buttonStyle(PillButtonStyle(prominent: ticket.reason == "PR to review"))
                .help(pr.absoluteString)
            }
            if let worktree = ticket.worktree {
                Button { NSWorkspace.shared.open(worktree) } label: {
                    Label("Worktree", systemImage: "folder")
                }
                .buttonStyle(PillButtonStyle(tint: .secondary))
                .help(worktree.path)
            }
        }
        .padding(.top, 2)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(Array(ticket.recentLines.enumerated()), id: \.offset) { _, line in
                Text(line)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .textSelection(.enabled)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.05)))
        .transition(.opacity)
    }

    /// "#9" for a GitHub PR (the repo is in its tooltip), otherwise the URL without its scheme.
    private func prLabel(_ url: URL) -> String {
        let parts = url.pathComponents.filter { $0 != "/" }
        if parts.count >= 4, parts[2] == "pull" {
            return "PR #\(parts[3])"
        }
        return (url.host ?? "") + url.path
    }

    /// The latest progress line, without what the status line already says:
    /// its phase, or that it parked and with which label.
    private var summary: String? {
        guard var text = ticket.summary else { return nil }
        for pattern in [#"^Parked · agent:[\w-]+( · )?"#, #"^Phase \d+ · (slice \d+/\d+ · )?"#, #"^PR opened · \S+"#] {
            text = text.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
        }
        return text.isEmpty ? nil : text.prefix(1).uppercased() + text.dropFirst()
    }

    private var seed: Int { ticket.id.unicodeScalars.reduce(0) { $0 &+ Int($1.value) } }
}

/// A thin capsule bar, coloured to match the ticket even when the window isn't key.
struct ProgressBar: View {
    let fraction: Double
    let color: Color

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.1))
                Capsule().fill(color).frame(width: max(5, proxy.size.width * min(max(fraction, 0), 1)))
            }
        }
        .frame(height: 5)
    }
}

/// A capsule button for links: tinted, filled when it's the thing to click.
struct PillButtonStyle: ButtonStyle {
    var tint: Color = .accentColor
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        PillButton(configuration: configuration, tint: tint, prominent: prominent)
    }

    private struct PillButton: View {
        let configuration: ButtonStyleConfiguration
        let tint: Color
        let prominent: Bool
        @State private var hovering = false

        var body: some View {
            configuration.label
                .font(.caption.weight(.medium))
                .labelStyle(.titleAndIcon)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .foregroundStyle(prominent ? Color.white : tint)
                .background(Capsule().fill(prominent ? tint.opacity(hovering ? 0.85 : 1) : tint.opacity(hovering ? 0.2 : 0.11)))
                .opacity(configuration.isPressed ? 0.7 : 1)
                .contentShape(Capsule())
                .onHover { hovering = $0 }
                .pointingHandCursor()
        }
    }
}

extension View {
    func pointingHandCursor() -> some View {
        onHover { inside in
            if inside { NSCursor.pointingHand.push() } else { NSCursor.pop() }
        }
    }
}

struct FooterView: View {
    @EnvironmentObject private var store: Store
    @State private var openAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        HStack(spacing: 10) {
            Toggle("Open at login", isOn: $openAtLogin)
                .toggleStyle(.checkbox)
                .font(.caption)
                .onChange(of: openAtLogin) { enabled in
                    do {
                        if enabled {
                            try SMAppService.mainApp.register()
                        } else {
                            try SMAppService.mainApp.unregister()
                        }
                    } catch {
                        openAtLogin = SMAppService.mainApp.status == .enabled
                    }
                }
            Spacer()
            Text("Updated \(store.updated.formatted(date: .omitted, time: .standard))")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.tertiary)
            Button { store.refresh() } label: { Image(systemName: "arrow.clockwise") }
                .help("Refresh")
            Button { NSApp.terminate(nil) } label: { Image(systemName: "power") }
                .help("Quit Agent Status")
        }
        .buttonStyle(.borderless)
        .controlSize(.small)
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
    }
}
