import AppKit
import SwiftUI

/// `AgentStatus --print [--root <dir>]` prints the current view as text and
/// exits, for checking what the app would show;
/// `AgentStatus --snapshot <file.png> [--dark] [--root <dir>]` saves the panel
/// as an image; otherwise it runs the app.
@main
enum Entry {
    @MainActor static func main() {
        let arguments = CommandLine.arguments
        if arguments.contains("--print") {
            printState(root: root(from: arguments))
        } else if let index = arguments.firstIndex(of: "--snapshot"), index + 1 < arguments.count {
            snapshot(root: root(from: arguments), to: arguments[index + 1], dark: arguments.contains("--dark"))
        } else {
            AgentStatusApp.main()
        }
    }

    static func root(from arguments: [String]) -> URL {
        if let index = arguments.firstIndex(of: "--root"), index + 1 < arguments.count {
            return URL(fileURLWithPath: (arguments[index + 1] as NSString).expandingTildeInPath)
        }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".bishop")
    }

    static func printState(root: URL) {
        let now = Date()
        let overview = StateReader.read(root: root, now: now)
        let projects = overview.projects
        let overall = projects.map(\.health).max() ?? .grey
        print("overall: \(overall)")
        for project in projects {
            let age = project.statusUpdated.map { StateReader.ago(now.timeIntervalSince($0)) } ?? "-"
            print("\n\(project.name) [\(project.health)] loop=\(project.loop ?? "-") ticked=\(age) stale=\(project.stale)")
            for ticket in project.tickets {
                let progress = ticket.progress.map { progress in
                    let inPhase = progress.phaseStarted.map { " (\(StateReader.ago(now.timeIntervalSince($0))) in phase)" } ?? ""
                    let slices = progress.slices.map { " [\($0) slices]" } ?? ""
                    return "\(Int(progress.fraction * 100))% \(progress.stage)\(inPhase)\(slices)"
                } ?? "-"
                print("  \(ticket.ticket) [\(ticket.health)] \(ticket.reason) | \(progress) | \(ticket.summary ?? "-")")
                print("      linear: \(ticket.url?.absoluteString ?? "-")  pr: \(ticket.prURL?.absoluteString ?? "-")")
            }
        }
        if !overview.doneToday.isEmpty {
            print("\ndone today:")
            for done in overview.doneToday {
                let time = done.finishedAt.formatted(date: .omitted, time: .shortened)
                print("  \(done.ticket) \(done.status) at \(time) · \(done.title ?? "-") | pr: \(done.prURL?.absoluteString ?? "-")")
            }
        }
    }

    /// Renders the panel offscreen, as it looks when opened, to a PNG.
    @MainActor static func snapshot(root: URL, to path: String, dark: Bool) {
        _ = NSApplication.shared
        let view = PanelView()
            .environmentObject(Store(root: root))
            .background(Color(nsColor: .windowBackgroundColor))
        let hosting = NSHostingView(rootView: view)
        hosting.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: hosting.fittingSize),
            styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = hosting
        // Let the scroll view measure its content, then size to fit again.
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        window.setContentSize(hosting.fittingSize)
        hosting.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))

        guard let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else { return }
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        do {
            try rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
            print("Saved \(path)")
        } catch {
            print("Couldn't save \(path): \(error)")
        }
    }
}

struct AgentStatusApp: App {
    @StateObject private var store = Store(root: Entry.root(from: CommandLine.arguments))

    var body: some Scene {
        MenuBarExtra {
            PanelView()
                .environmentObject(store)
        } label: {
            Image(nsImage: StatusIcon.image(health: store.health, count: store.needsYou))
        }
        .menuBarExtraStyle(.window)
    }
}

/// The menu bar icon: a dot in the overall colour, plus how many tickets need you.
enum StatusIcon {
    static func image(health: Health, count: Int) -> NSImage {
        let text = count > 0 ? NSAttributedString(
            string: "\(count)",
            attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold),
                .foregroundColor: NSColor.labelColor,
            ]) : nil
        let dot: CGFloat = 10
        let gap: CGFloat = 4
        let textWidth = ceil(text?.size().width ?? 0)
        let size = NSSize(width: dot + (text == nil ? 0 : gap + textWidth), height: 16)

        let image = NSImage(size: size, flipped: false) { _ in
            health.nsColor.setFill()
            NSBezierPath(ovalIn: NSRect(x: 0, y: (16 - dot) / 2, width: dot, height: dot)).fill()
            if let text {
                text.draw(at: NSPoint(x: dot + gap, y: (16 - text.size().height) / 2))
            }
            return true
        }
        image.isTemplate = false
        return image
    }
}
