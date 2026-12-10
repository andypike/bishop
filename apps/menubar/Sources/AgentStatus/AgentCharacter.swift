import SwiftUI

/// A small robot that acts out what a ticket's agent is doing: reading,
/// planning, building, checking, asking for you, celebrating a PR, stuck or
/// asleep. Still when Reduce motion is on.
struct AgentCharacter: View {
    let mood: AgentMood
    let tint: Color
    /// Offsets the animation so a column of robots doesn't move in step.
    var seed: Int = 0
    var size: CGFloat = 36

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { context in
            let t = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate + Double(seed % 97) * 0.37
            robot(t: t)
        }
        .frame(width: size, height: size)
        .accessibilityLabel(accessibilityText)
    }

    private func robot(t: Double) -> some View {
        let unit = size / 36
        return ZStack {
            // Antenna, its light pulsing in the ticket's colour.
            Capsule()
                .fill(bodyColor.opacity(0.8))
                .frame(width: 1.5 * unit, height: 5 * unit)
                .offset(y: -13 * unit)
            Circle()
                .fill(tint)
                .frame(width: 4.5 * unit, height: 4.5 * unit)
                .opacity(antennaOpacity(t))
                .offset(y: -16 * unit)

            // Head.
            RoundedRectangle(cornerRadius: 6 * unit, style: .continuous)
                .fill(bodyColor.gradient)
                .frame(width: 24 * unit, height: 19 * unit)
                .overlay(face(t: t, unit: unit))
                .offset(y: -1 * unit)

            prop(t: t, unit: unit)
        }
        .offset(x: sway(t) * unit, y: bounce(t) * unit)
        .opacity(mood == .idle ? 0.55 : 1)
    }

    // MARK: - Face

    @ViewBuilder private func face(t: Double, unit: CGFloat) -> some View {
        HStack(spacing: 6 * unit) {
            eye(t: t, unit: unit)
            eye(t: t, unit: unit)
        }
        .offset(x: gaze(t) * unit, y: (mood == .planning ? -2 : 0) * unit)
    }

    @ViewBuilder private func eye(t: Double, unit: CGFloat) -> some View {
        switch mood {
        case .stuck:
            Image(systemName: "xmark")
                .font(.system(size: 5 * unit, weight: .black))
                .foregroundStyle(faceColor)
        case .sleeping, .idle:
            Capsule()
                .fill(faceColor)
                .frame(width: 5 * unit, height: 1.5 * unit)
        case .celebrating:
            // Happy, upturned eyes.
            Image(systemName: "chevron.up")
                .font(.system(size: 5 * unit, weight: .black))
                .foregroundStyle(faceColor)
        default:
            Capsule()
                .fill(faceColor)
                .frame(width: 4 * unit, height: 6 * unit * blink(t))
        }
    }

    // MARK: - Props

    @ViewBuilder private func prop(t: Double, unit: CGFloat) -> some View {
        let corner = CGSize(width: 12 * unit, height: 10 * unit)
        switch mood {
        case .reading:
            symbol("magnifyingglass", unit: unit, weight: .bold)
                .offset(x: corner.width + cos(t * 3) * 1.5 * unit, y: corner.height + sin(t * 3) * 1.5 * unit)
        case .planning:
            // Thought dots rising one after another.
            HStack(spacing: 1.5 * unit) {
                ForEach(0..<3) { index in
                    Circle()
                        .fill(Color.secondary)
                        .frame(width: 3 * unit, height: 3 * unit)
                        .opacity(0.3 + 0.7 * pulse(t * 2.5 - Double(index) * 0.6))
                }
            }
            .offset(x: 11 * unit, y: -13 * unit)
        case .building:
            symbol("hammer.fill", unit: unit)
                .rotationEffect(.degrees(-35 + 45 * pulse(t * 4)), anchor: .bottomTrailing)
                .offset(x: corner.width, y: corner.height)
        case .checking:
            symbol("checkmark.circle.fill", unit: unit)
                .foregroundStyle(Health.green.color)
                .scaleEffect(0.8 + 0.3 * pulse(t * 2))
                .offset(x: corner.width, y: corner.height)
        case .asking:
            symbol("hand.raised.fill", unit: unit)
                .rotationEffect(.degrees(sin(t * 7) * 18), anchor: .bottom)
                .offset(x: corner.width + 1 * unit, y: 4 * unit)
        case .celebrating:
            symbol("sparkles", unit: unit)
                .foregroundStyle(.yellow)
                .scaleEffect(0.7 + 0.4 * pulse(t * 3))
                .opacity(0.5 + 0.5 * pulse(t * 3))
                .offset(x: corner.width, y: -10 * unit)
        case .stuck:
            symbol("exclamationmark.triangle.fill", unit: unit)
                .foregroundStyle(tint)
                .offset(x: corner.width, y: corner.height)
        case .sleeping:
            // A "z" drifting up and fading, over and over.
            let phase = (t * 0.6).truncatingRemainder(dividingBy: 1)
            Text("z")
                .font(.system(size: 9 * unit, weight: .heavy, design: .rounded))
                .foregroundStyle(.secondary)
                .scaleEffect(0.6 + 0.6 * phase)
                .opacity(1 - phase)
                .offset(x: (10 + 4 * phase) * unit, y: (-8 - 10 * phase) * unit)
        case .idle:
            EmptyView()
        }
    }

    private func symbol(_ name: String, unit: CGFloat, weight: Font.Weight = .semibold) -> some View {
        Image(systemName: name)
            .font(.system(size: 11 * unit, weight: weight))
            .foregroundStyle(.secondary)
    }

    // MARK: - Motion

    private func bounce(_ t: Double) -> CGFloat {
        switch mood {
        case .building, .checking: return CGFloat(-abs(sin(t * 4)) * 1.5)
        case .asking: return CGFloat(-abs(sin(t * 3.5)) * 2.5)
        case .celebrating: return CGFloat(-abs(sin(t * 5)) * 3.5)
        case .sleeping, .idle: return CGFloat(sin(t * 1.2) * 0.8) // breathing
        default: return 0
        }
    }

    private func sway(_ t: Double) -> CGFloat {
        guard mood == .stuck else { return 0 }
        // A short head shake every couple of seconds.
        let phase = t.truncatingRemainder(dividingBy: 2.4)
        return phase < 0.5 ? CGFloat(sin(phase * 40) * 1.5) : 0
    }

    private func gaze(_ t: Double) -> CGFloat {
        switch mood {
        case .reading: return CGFloat(sin(t * 2) * 2.5)
        case .checking: return CGFloat(sin(t * 3) * 1.5)
        default: return 0
        }
    }

    /// 1 with the eyes open, dipping to a blink for a moment every few seconds.
    private func blink(_ t: Double) -> CGFloat {
        let phase = t.truncatingRemainder(dividingBy: 3.7)
        return phase < 0.12 ? 0.2 : 1
    }

    private func antennaOpacity(_ t: Double) -> Double {
        switch mood {
        case .idle: return 0.4
        case .asking, .stuck: return 0.4 + 0.6 * pulse(t * 3)
        default: return 0.6 + 0.4 * pulse(t * 1.5)
        }
    }

    /// 0…1…0, smoothly, once per unit of `x`.
    private func pulse(_ x: Double) -> Double { (sin(x * .pi * 2) + 1) / 2 }

    private var bodyColor: Color { Color(nsColor: .tertiaryLabelColor) }
    private var faceColor: Color { Color(nsColor: .windowBackgroundColor) }

    private var accessibilityText: String {
        switch mood {
        case .idle: return "Agent idle"
        case .reading: return "Agent investigating"
        case .planning: return "Agent planning"
        case .building: return "Agent building"
        case .checking: return "Agent checking its work"
        case .asking: return "Agent needs you"
        case .celebrating: return "Agent opened a PR"
        case .stuck: return "Agent stuck"
        case .sleeping: return "Agent quiet"
        }
    }
}
