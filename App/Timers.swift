import ActivityKit
import SwiftUI
import UserNotifications

/// Lock screen and Dynamic Island timers. iOS answers such a request slowly, so it is made away
/// from the main thread, one after another.
enum LiveTimer {
    private static var last: Task<Void, Never>?

    private static func queue(_ work: @escaping @Sendable () async -> Void) {
        let before = last
        last = Task.detached(priority: .userInitiated) {
            _ = await before?.value
            await work()
        }
    }

    /// Everything asked for so far is done. In the background iOS stops the app right after the answer.
    static func settled() async {
        let task = await MainActor.run { last }
        _ = await task?.value
    }

    static func start(kind: String, title: String, detail: String, finished: String, icon: String, color: String, start: Date, end: Date) {
        let state = TimerAttributes.ContentState(start: start, end: end, title: title, detail: detail, finished: finished)
        let content = ActivityContent(state: state, staleDate: end)
        let attributes = TimerAttributes(kind: kind, color: color, icon: icon, english: Lang.english)
        queue {
            guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
            if let live = Activity<TimerAttributes>.activities.first(where: { $0.attributes.kind == kind }) {
                await live.update(content)
            } else {
                _ = try? Activity.request(attributes: attributes, content: content, pushType: nil)
            }
        }
    }

    static func stop(kind: String) {
        queue {
            for live in Activity<TimerAttributes>.activities where live.attributes.kind == kind { await live.end(nil, dismissalPolicy: .immediate) }
        }
    }
}

/// One-off notification at the end of a timer. These ignore quiet hours.
enum TimerAlarm {
    static func set(_ id: String, at date: Date, title: String, body: String, category: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.categoryIdentifier = category
        content.sound = Notifier.sound(Prefs.shared.reminders.sound) ?? .default
        content.userInfo = ["kind": category]
        let wait = max(1, date.timeIntervalSinceNow)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: wait, repeats: false)))
    }

    static func cancel(_ id: String) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [id])
    }
}

/// Rest between sets.
@Observable
final class RestTimer {
    static let shared = RestTimer()
    private(set) var end: Date?
    private(set) var start = Date()
    private(set) var label = ""
    @ObservationIgnored private var task: Task<Void, Never>?

    private struct Saved: Codable {
        var start: Date
        var end: Date
        var label: String
    }

    /// iOS may close the app during a long rest, then the timer goes on from where it was.
    private init() {
        guard let s = Json.decode(Saved.self, UserDefaults.standard.string(forKey: "timer.rest") ?? ""), s.end > Date() else { return }
        start = s.start
        end = s.end
        label = s.label
    }

    private func save() { UserDefaults.standard.set(end.map { Json.encode(Saved(start: start, end: $0, label: label)) }, forKey: "timer.rest") }

    var total: TimeInterval { max(1, (end ?? start).timeIntervalSince(start)) }

    func run(_ seconds: Int, label: String = "") {
        guard seconds > 0 else { return }
        self.label = label
        start = Date()
        Motion.run { end = start.addingTimeInterval(Double(seconds)) }
        arm()
    }

    func add(_ seconds: Int) {
        guard let old = end else { return run(max(10, seconds), label: label) }
        let new = old.addingTimeInterval(Double(seconds))
        if new <= Date() { return stop() }
        end = new
        arm()
        Haptic.tap()
    }

    func stop() {
        task?.cancel()
        Motion.run { end = nil }
        save()
        TimerAlarm.cancel("projecta.rest")
        LiveTimer.stop(kind: "rest")
    }

    private func arm() {
        guard let end else { return }
        save()
        let body = label.isEmpty ? L("Пора на следующий подход", "Time for the next set") : L("Дальше: \(label)", "Next: \(label)")
        TimerAlarm.set("projecta.rest", at: end, title: L("Отдых окончен", "Rest is over"), body: body, category: "REST")
        LiveTimer.start(kind: "rest", title: L("Отдых", "Rest"), detail: label, finished: L("Пора на подход", "Time for a set"), icon: "timer", color: Theme.shared.accentHex, start: start, end: end)
        task?.cancel()
        task = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(max(0, end.timeIntervalSinceNow)))
            guard !Task.isCancelled, let self, self.end == end else { return }
            Haptic.warning()
            Sound.play("bell")
            try? await Task.sleep(for: .seconds(2))
            if self.end == end { self.stop() }
        }
    }

    /// The app is open again. The timer may be long over, or its picture is left on the lock screen.
    func check() {
        guard let end else { return LiveTimer.stop(kind: "rest") }
        if end < Date().addingTimeInterval(-3) { stop() } else if task == nil { arm() }
    }
}

/// Focus timer: work and break in turn, time is added to the chosen task.
@Observable
final class FocusTimer {
    static let shared = FocusTimer()

    struct State: Codable, Equatable, Identifiable {
        var id: Date { end }
        var taskId: String?
        var title: String
        var rest: Bool
        var start: Date
        var end: Date
        var pausedLeft: Double?
        var day: Day
        var round: Int
    }

    private(set) var state: State?
    @ObservationIgnored private var task: Task<Void, Never>?

    private init() {
        state = Json.decode(State.self, UserDefaults.standard.string(forKey: "focus.state") ?? "")
    }

    private func save() { UserDefaults.standard.set(state.map { Json.encode($0) }, forKey: "focus.state") }

    var paused: Bool { state?.pausedLeft != nil }
    var length: Double { state.map { $0.end.timeIntervalSince($0.start) } ?? 1 }

    func left(_ now: Date) -> Double {
        guard let state else { return 0 }
        return max(0, state.pausedLeft ?? state.end.timeIntervalSince(now))
    }

    func begin(_ t: TaskItem?, minutes: Int, rest: Bool = false, round: Int = 1) {
        let now = Date()
        Motion.run {
            state = State(taskId: t?.id ?? (rest ? state?.taskId : nil), title: t?.title ?? (rest ? state?.title ?? "" : L("Фокус", "Focus")), rest: rest, start: now,
                          end: now.addingTimeInterval(Double(minutes * 60)), day: Store.shared.today, round: round)
        }
        arm()
        Haptic.firm()
    }

    func pause() {
        guard var s = state, s.pausedLeft == nil else { return }
        s.pausedLeft = max(1, s.end.timeIntervalSinceNow)
        state = s
        disarm()
        save()
    }

    func resume() {
        guard var s = state, let left = s.pausedLeft else { return }
        let whole = s.end.timeIntervalSince(s.start)
        s.end = Date().addingTimeInterval(left)
        s.start = s.end.addingTimeInterval(-whole)
        s.pausedLeft = nil
        state = s
        arm()
    }

    func add(_ seconds: Int) {
        guard var s = state else { return }
        if let left = s.pausedLeft { s.pausedLeft = max(5, left + Double(seconds)) }
        s.end = s.end.addingTimeInterval(Double(seconds))
        if s.end <= Date() && s.pausedLeft == nil { return finish() }
        state = s
        if s.pausedLeft == nil { arm() } else { save() }
    }

    /// Ends the period now; time worked so far is kept.
    func stop() {
        guard let s = state else { return }
        if !s.rest { credit(Int(s.end.timeIntervalSince(s.start) - left(Date())), s) }
        disarm()
        Motion.run { state = nil }
        save()
    }

    private func finish() {
        guard let s = state else { return }
        if !s.rest { credit(Int(s.end.timeIntervalSince(s.start)), s) }
        disarm(keepAlarm: true)
        Haptic.success()
        Sound.play("bell")
        Motion.run { state = nil }
        save()
        Router.shared.focusDone = s
    }

    private func credit(_ seconds: Int, _ s: State) {
        guard seconds >= 30 else { return }
        let d = UserDefaults.standard
        d.set(d.integer(forKey: "focus.total") + seconds, forKey: "focus.total")
        if let id = s.taskId { Store.shared.addFocus(seconds, id, s.day) }
    }

    private func arm() {
        guard let s = state else { return }
        save()
        let title = s.rest ? L("Перерыв окончен", "Break is over") : L("Время фокуса вышло", "Focus time is over")
        TimerAlarm.set("projecta.focus", at: s.end, title: title, body: s.rest ? L("Возвращаемся к делу", "Back to work") : (s.title.isEmpty ? L("Сделай перерыв", "Take a break") : s.title), category: "FOCUS")
        LiveTimer.start(kind: "focus", title: s.rest ? L("Перерыв", "Break") : L("Фокус", "Focus"), detail: s.title, finished: L("Готово", "Done"), icon: s.rest ? "cup.and.saucer.fill" : "scope",
                        color: s.rest ? "#30D158" : Theme.shared.accentHex, start: s.start, end: s.end)
        task?.cancel()
        task = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(max(0, s.end.timeIntervalSinceNow)))
            if !Task.isCancelled, let self, self.state == s { self.finish() }
        }
    }

    private func disarm(keepAlarm: Bool = false) {
        task?.cancel()
        if !keepAlarm { TimerAlarm.cancel("projecta.focus") }
        LiveTimer.stop(kind: "focus")
    }

    /// Finishes a period that ended while the app was closed.
    func check() {
        guard let s = state, s.pausedLeft == nil else { return LiveTimer.stop(kind: "focus") }
        if s.end <= Date() { finish() } else { arm() }
    }
}

/// Meditation timer. `mind.end` is the key version 1 used.
@Observable
final class MindTimer {
    static let shared = MindTimer()
    private(set) var end: Date?
    private(set) var seconds = 300
    @ObservationIgnored private var task: Task<Void, Never>?

    private init() {
        let t = UserDefaults.standard.double(forKey: "mind.end")
        if t > 0 { end = Date(timeIntervalSince1970: t); seconds = Prefs.shared.meditationSeconds }
    }

    func begin(_ s: Int) {
        seconds = s
        Prefs.shared.meditationSeconds = s
        Motion.run { end = Date().addingTimeInterval(Double(s)) }
        UserDefaults.standard.set(end?.timeIntervalSince1970, forKey: "mind.end")
        if Prefs.shared.meditationBell { Sound.play("bell", force: true) }
        arm()
    }

    func cancel() {
        task?.cancel()
        clear()
        TimerAlarm.cancel("projecta.mind")
    }

    private func clear() {
        LiveTimer.stop(kind: "mind")
        Motion.run { end = nil }
        UserDefaults.standard.removeObject(forKey: "mind.end")
    }

    private func arm() {
        guard let end else { return }
        TimerAlarm.set("projecta.mind", at: end, title: L("Медитация завершена", "Meditation complete"), body: L("Сеанс записан", "The session is saved"), category: "MIND")
        LiveTimer.start(kind: "mind", title: L("Медитация", "Meditation"), detail: L("Дыши спокойно", "Breathe calmly"), finished: L("Готово", "Done"), icon: "leaf.fill", color: "#66D4CF",
                        start: end.addingTimeInterval(-Double(seconds)), end: end)
        task?.cancel()
        task = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(max(0, end.timeIntervalSinceNow)))
            if !Task.isCancelled { self?.check() }
        }
    }

    func check() {
        guard let end else { return LiveTimer.stop(kind: "mind") }
        if end > Date() { return arm() }
        Store.shared.addMeditation(end: end, seconds: seconds)
        if Prefs.shared.meditationBell { Sound.play("bell", force: true) }
        Haptic.success()
        clear()
    }
}
