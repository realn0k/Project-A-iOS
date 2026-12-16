import Foundation
import UserNotifications

// Напоминания на iPhone: добавки, тренировка, питание — как на компьютере,
// только заранее, локальными уведомлениями на 7 дней вперёд.
@MainActor
enum Reminders {
    private struct Item {
        let id: String
        let date: Date
        let title: String
        let body: String
    }

    static func shortName(_ name: String) -> String {
        var n = name
        if let r = n.range(of: " (") { n = String(n[..<r.lowerBound]) }
        if let r = n.range(of: " / ") { n = String(n[..<r.lowerBound]) }
        if n.count > 30 { n = String(n.prefix(29)) + "…" }
        return n
    }

    static func workoutGoalsText(_ store: DataStore, _ session: [PlanExercise]) -> String {
        var ups: [String] = []
        var reps: [String] = []
        for e in session {
            let t = store.target(e)
            if !t.has { continue }
            if t.weightUp {
                ups.append(shortName(store.exName(e.id)) + ": " + t.text + " (" + t.hint + ")")
            } else {
                reps.append(shortName(store.exName(e.id)) + ": " + t.text)
            }
        }
        if ups.isEmpty && reps.isEmpty {
            return "\(session.count) " + Fmt.plural(session.count, "упражнение", "упражнения", "упражнений") +
                ". Отмечай галочками и записывай вес — буду подсказывать, сколько добавить."
        }
        var lines = ups
        if let first = reps.first {
            lines.append("+1–2 повтора: " + first)
            lines.append(contentsOf: reps.dropFirst())
        }
        if lines.count > 4 {
            let more = lines.count - 3
            lines = Array(lines.prefix(3))
            lines.append("и ещё \(more) — открой «Тренировку»")
        }
        return lines.joined(separator: "\n")
    }

    static func reschedule(_ store: DataStore) {
        let items = store.remindOn ? build(store) : []
        let requests: [UNNotificationRequest] = items.map { it in
            let content = UNMutableNotificationContent()
            content.title = it.title
            content.body = it.body
            content.sound = .default
            let comps = Days.cal.dateComponents([.year, .month, .day, .hour, .minute], from: it.date)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            return UNNotificationRequest(identifier: it.id, content: content, trigger: trigger)
        }
        let keep = Set(requests.map { $0.identifier })
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { pending in
            let stale = pending.map { $0.identifier }.filter { $0.hasPrefix("pa.") && !keep.contains($0) }
            center.removePendingNotificationRequests(withIdentifiers: stale)
            for r in requests { center.add(r) }
        }
    }

    private static func build(_ store: DataStore) -> [Item] {
        var items: [Item] = []
        let now = Date()
        let today = Days.today
        for k in 0..<7 {
            let d = Days.add(today, k)
            let key = Days.key(d)
            let isToday = k == 0

            // добавки: всё, что приходится на одно время, — одним уведомлением
            var byTime: [String: [String]] = [:]
            for s in store.supplements where s.remind {
                let plan = store.planFor(s, d)
                if !plan.scheduled { continue }
                if plan.anyTime {
                    var left = plan.times.count
                    if isToday { left = (0..<plan.times.count).filter { !store.isTaken(d, s.id, $0) }.count }
                    if left == 0 { continue }
                    let line = s.name + " — " + (plan.times.count == 1
                        ? Supplement.doseText(plan.dose, s.unit) + " сегодня"
                        : "ещё \(left) из \(plan.times.count) за сегодня")
                    byTime[s.remindAt, default: []].append(line)
                } else {
                    for (i, t) in plan.times.enumerated() {
                        if isToday && store.isTaken(d, s.id, i) { continue }
                        byTime[t, default: []].append(s.name + " — " + Supplement.doseText(plan.dose, s.unit))
                    }
                }
            }
            for (t, lines) in byTime {
                guard let at = Days.at(d, t), at > now else { continue }
                items.append(Item(id: "pa.s.\(key).\(t)", date: at,
                                  title: lines.count == 1 ? "Пора принять добавку" : "Пора принять добавки",
                                  body: lines.joined(separator: "\n")))
            }

            // тренировка
            if store.remindWorkout, let at = Days.at(d, store.workoutTime), at > now {
                let session = store.sessionExercises(d)
                if !session.isEmpty && store.doneCount(d, session) < session.count {
                    let focus = store.sessionTitle(d).focus.lowercased()
                    items.append(Item(id: "pa.w.\(key)", date: at, title: "Сегодня: " + focus,
                                      body: workoutGoalsText(store, session)))
                }
            }

            // питание
            if store.remindNutr {
                let keys = store.remindNutrKeys.filter { store.track[$0] && !Nutr.isLimit[$0] }
                if !keys.isEmpty {
                    for t in store.remindNutrTimes {
                        guard let at = Days.at(d, t), at > now else { continue }
                        var lacks: [String] = []
                        for n in keys {
                            let goal = store.goalOf(n)
                            if goal <= 0 { continue }
                            if isToday {
                                let total = store.total(d, n)
                                if total < goal * 0.98 { lacks.append(Nutr.titles[n] + ": ещё " + Nutr.amount(n, goal - total)) }
                            } else {
                                lacks.append(Nutr.titles[n] + ": норма " + Nutr.amount(n, goal))
                            }
                        }
                        if lacks.isEmpty { continue }
                        items.append(Item(id: "pa.n.\(key).\(t)", date: at,
                                          title: isToday ? "Добери норму питания" : "Проверь, добрал ли норму",
                                          body: lacks.joined(separator: "\n")))
                    }
                }
            }
        }
        items.sort { $0.date < $1.date }
        return Array(items.prefix(60))
    }

    static func test() {
        let content = UNMutableNotificationContent()
        content.title = "Project A"
        content.body = "Так будут выглядеть напоминания. Нажми на уведомление, чтобы открыть приложение."
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 3, repeats: false)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "pa.test", content: content, trigger: trigger))
    }

    static func status(_ done: @escaping (UNAuthorizationStatus) -> Void) {
        UNUserNotificationCenter.current().getNotificationSettings { s in
            let st = s.authorizationStatus
            Task { @MainActor in done(st) }
        }
    }
}
