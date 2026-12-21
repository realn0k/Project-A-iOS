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
            return "\(session.count) " + Fmt.plural(session.count, tr("упражнение", "exercise"), tr("упражнения", "exercises"), tr("упражнений", "exercises")) +
                tr(". Отмечай галочками и записывай вес — буду подсказывать, сколько добавить.", ". Check off exercises and log your weights to get suggestions for your next session.")
        }
        var lines = ups
        if let first = reps.first {
            lines.append(tr("+1–2 повтора: ", "+1 - 2 repeat: ") + first)
            lines.append(contentsOf: reps.dropFirst())
        }
        if lines.count > 4 {
            let more = lines.count - 3
            lines = Array(lines.prefix(3))
            lines.append(tr("и ещё \(more) — открой «Тренировку»","and \(more) more · open Workout"))
        }
        return lines.joined(separator: "\n")
    }

    private static var generation = 0
    static func quiet(_ date: Date) -> Bool {
        let hour = Days.cal.component(.hour,from:date)
        switch UserDefaults.standard.integer(forKey:"quietHours") {
        case 1: return hour >= 22 || hour < 8
        case 2: return hour >= 23 || hour < 7
        case 3: return hour >= 21 || hour < 9
        default: return false
        }
    }
    static func reschedule(_ store: DataStore) {
        generation += 1
        let ticket = generation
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
        Task { @MainActor in
            let pending = await center.pendingNotificationRequests()
            guard ticket == generation else { return }
            let stale = pending.map { $0.identifier }.filter { ($0.hasPrefix("pa.day.") || $0.hasPrefix("pa.s.") || $0.hasPrefix("pa.w.") || $0.hasPrefix("pa.n.")) && !keep.contains($0) }
            center.removePendingNotificationRequests(withIdentifiers: stale)
            for r in requests { center.add(r, withCompletionHandler:nil) }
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

            let hidden = UserDefaults.standard.bool(forKey:"privateTasks")
            let due = store.book.tasks(d).filter { $0.time != "-" && !store.book.done($0,d) }
            var tasksByTime: [Date:[String]] = [:]
            for item in due {
                guard let at = Days.at(d,item.time) else { continue }
                let label = (item.important ? "★ " : "") + item.title
                if at > now { tasksByTime[at,default:[]].append(label) }
                let retry = at.addingTimeInterval(1800)
                if item.important && retry > now && Days.cal.isDate(retry,inSameDayAs:d) {
                    tasksByTime[retry,default:[]].append(label)
                }
            }
            for (at,titles) in tasksByTime {
                let body = hidden ? tr("Пора проверить список дел","Check your task list") : titles.joined(separator:" · ")
                items.append(Item(id:"pa.day."+key+"."+Days.timeString(at),date:at,title:tr("Задачи","Tasks"),body:body))
            }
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
                        ? Supplement.doseText(plan.dose, s.unit) + tr(" сегодня", " Today")
                        : tr("ещё \(left) из \(plan.times.count) за сегодня","\(left) of \(plan.times.count) remaining today"))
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
                                  title: lines.count == 1 ? tr("Пора принять добавку", "Time to take your supplement") : tr("Пора принять добавки", "Time to take your supplements"),
                                  body: lines.joined(separator: "\n")))
            }

            // тренировка
            if store.remindWorkout, let at = Days.at(d, store.workoutTime), at > now {
                let session = store.sessionExercises(d)
                if !session.isEmpty && store.doneCount(d, session) < session.count {
                    let focus = store.sessionTitle(d).focus.lowercased()
                    items.append(Item(id: "pa.w.\(key)", date: at, title: tr("Сегодня: ", "Today: ") + focus,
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
                                if total < goal * 0.98 { lacks.append(Nutr.titles[n] + tr(": ещё ", ": More ") + Nutr.amount(n, goal - total)) }
                            } else {
                                lacks.append(Nutr.titles[n] + tr(": норма ", ":: Standard ") + Nutr.amount(n, goal))
                            }
                        }
                        if lacks.isEmpty { continue }
                        items.append(Item(id: "pa.n.\(key).\(t)", date: at,
                                          title: isToday ? tr("Добери норму питания", "Reach your nutrition targets") : tr("Проверь, добрал ли норму", "Check your nutrition targets"),
                                          body: lacks.joined(separator: "\n")))
                    }
                }
            }
        }
        items.removeAll { quiet($0.date) }
        items.sort { $0.date < $1.date }
        return Array(items.prefix(60))
    }

    static func test() {
        let content = UNMutableNotificationContent()
        content.title = "Project A"
        content.body = tr("Так будут выглядеть напоминания. Нажми на уведомление, чтобы открыть приложение.", "This is how reminders look.")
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
