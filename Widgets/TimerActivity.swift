import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

/// Rest, focus and meditation timers on the lock screen and in the Dynamic Island.
struct TimerActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TimerAttributes.self) { c in
            TimerLockView(timer: c.attributes, state: c.state, over: c.isStale)
                .activityBackgroundTint(Color.black.opacity(0.6))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { c in
            let color = Color(hex: c.attributes.color)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(c.state.title, systemImage: c.attributes.icon).font(.headline).foregroundStyle(color).padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    TimerText(state: c.state, over: c.isStale).font(.title2.weight(.bold)).frame(maxWidth: 90, alignment: .trailing).padding(.trailing, 6)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 10) {
                        TimerLine(state: c.state, color: color, over: c.isStale)
                        TimerButtons(timer: c.attributes, over: c.isStale)
                    }
                    .padding(.horizontal, 6)
                }
            } compactLeading: {
                Image(systemName: c.attributes.icon).foregroundStyle(color)
            } compactTrailing: {
                TimerText(state: c.state, over: c.isStale).font(.caption.weight(.semibold)).foregroundStyle(color).frame(maxWidth: 44)
            } minimal: {
                Image(systemName: c.attributes.icon).foregroundStyle(color)
            }
            .keylineTint(color)
        }
    }
}

/// Counts down by itself, without waking the app.
private struct TimerText: View {
    var state: TimerAttributes.ContentState
    var over: Bool

    var body: some View {
        if over { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color(hex: "#30D158")) } else {
            Text(timerInterval: state.start...max(state.start, state.end), countsDown: true).monospacedDigit().multilineTextAlignment(.trailing).contentTransition(.numericText(countsDown: true))
        }
    }
}

private struct TimerLine: View {
    var state: TimerAttributes.ContentState
    var color: Color
    var over: Bool

    var body: some View {
        if over { Capsule().fill(Color(hex: "#30D158")).frame(height: 6) } else {
            ProgressView(timerInterval: state.start...max(state.start, state.end), countsDown: true) { EmptyView() } currentValueLabel: { EmptyView() }.progressViewStyle(.linear).tint(color)
        }
    }
}

private struct TimerButtons: View {
    var timer: TimerAttributes
    var over: Bool

    /// Rest is extended by half a minute, focus by five.
    private var step: Int { timer.kind == "focus" ? 300 : 30 }

    private var stepText: String {
        if step >= 60 { return timer.english ? "+\(step / 60) min" : "+\(step / 60) мин" }
        return timer.english ? "+\(step) s" : "+\(step) с"
    }

    var body: some View {
        HStack(spacing: 10) {
            if timer.kind != "mind" && !over { button(TimerAddIntent(kind: timer.kind, seconds: step), stepText, "plus", 0.22) }
            button(TimerStopIntent(kind: timer.kind), over ? (timer.english ? "Close" : "Закрыть") : (timer.english ? "Stop" : "Стоп"), over ? "checkmark" : "stop.fill", 0.12)
        }
    }

    private func button<I: AppIntent>(_ intent: I, _ title: String, _ icon: String, _ shade: Double) -> some View {
        Button(intent: intent) {
            Label(title, systemImage: icon).font(.subheadline.weight(.semibold)).foregroundStyle(.white).frame(maxWidth: .infinity).padding(.vertical, 9).background(Color.white.opacity(shade), in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

private struct TimerLockView: View {
    var timer: TimerAttributes
    var state: TimerAttributes.ContentState
    var over: Bool

    var body: some View {
        let color = Color(hex: timer.color)
        VStack(spacing: 12) {
            HStack(spacing: 13) {
                Image(systemName: over ? "checkmark" : timer.icon).font(.headline).foregroundStyle(.white).frame(width: 42, height: 42).background(over ? Color(hex: "#30D158") : color, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(over ? state.finished : state.title).font(.headline).foregroundStyle(.white)
                    if !state.detail.isEmpty { Text(state.detail).font(.subheadline).foregroundStyle(.white.opacity(0.7)).lineLimit(1) }
                }
                Spacer(minLength: 6)
                if !over { TimerText(state: state, over: false).font(.system(size: 36, weight: .bold, design: .rounded)).foregroundStyle(.white).frame(maxWidth: 122, alignment: .trailing) }
            }
            TimerLine(state: state, color: color, over: over)
            TimerButtons(timer: timer, over: over)
        }
        .padding(16)
        .widgetURL(URL(string: timer.kind == "rest" ? "projectaday://training" : timer.kind == "focus" ? "projectaday://focus" : "projectaday://meditation"))
    }
}
