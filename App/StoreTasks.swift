import SwiftUI

/// A short message at the bottom with an optional way back.
@Observable
final class Snack {
    static let shared = Snack()
    struct Item: Equatable {
        var id = UUID()
        var text: String
        var icon: String
        static func == (a: Item, b: Item) -> Bool { a.id == b.id }
    }

    private(set) var item: Item?
    @ObservationIgnored private(set) var undo: (() -> Void)?

    func show(_ text: String, icon: String = "checkmark.circle.fill", undo: (() -> Void)? = nil) {
        let new = Item(text: text, icon: icon)
        self.undo = undo
        Motion.run { item = new }
        DispatchQueue.main.asyncAfter(deadline: .now() + (undo == nil ? 2.4 : 4.5)) { [weak self] in
            if self?.item == new { self?.hide() }
        }
    }

    func hide() {
        Motion.run { item = nil }
        undo = nil
    }

    func takeBack() {
        let action = undo
        hide()
        Motion.run { action?() }
        Haptic.firm()
    }
}

struct TaskSection: Identifiable {
    var id: String
    var title: String
    var icon: String
    var color: String
    var items: [TaskItem]
}

extension Store {
    struct Counted {
        var tasks: [Day: [TaskItem]] = [:]
        var progress: [Day: (done: Int, total: Int)] = [:]
        var streaks: [String: Int] = [:]
        var perfect: Int?
        var overdue: [TaskItem]?
    }

    // All of these read `book` first: a view that asks has to follow the tasks even when the answer is known.

    /// Tasks of a day by time.
    func tasks(on day: Day) -> [TaskItem] {
        let book = self.book
        if let known = counted.tasks[day] { return known }
        let list = book.tasks(on: day)
        counted.tasks[day] = list
        return list
    }

    func progress(_ day: Day) -> (done: Int, total: Int) {
        let book = self.book
        if let known = counted.progress[day] { return known }
        let p = book.progress(day)
        counted.progress[day] = p
        return p
    }

    /// Current streak of a repeating task.
    func streak(_ id: String) -> Int {
        let book = self.book, today = self.today
        if let known = counted.streaks[id] { return known }
        let n = book.currentStreak(id, today: today)
        counted.streaks[id] = n
        return n
    }

    /// Days in a row when everything was done.
    var perfectStreak: Int {
        let book = self.book, today = self.today
        if let known = counted.perfect { return known }
        let n = book.perfectStreak(today: today)
        counted.perfect = n
        return n
    }

    var overdue: [TaskItem] {
        let book = self.book, today = self.today
        if let known = counted.overdue { return known }
        let list = book.overdue(today: today)
        counted.overdue = list
        return list
    }

    private func edit(_ change: (inout TaskBook) -> Void) {
        change(&book)
        touch("daily.txt", "tasks_plus.txt")
    }

    /// A change that can be taken back from the message at the bottom.
    private func edit(_ message: String, icon: String, _ change: (inout TaskBook) -> Void) {
        let old = book
        edit(change)
        Snack.shared.show(message, icon: icon) { [weak self] in self?.edit { $0.revert(to: old) } }
    }

    // MARK: Tasks

    func saveTask(_ t: TaskItem, replacing old: TaskItem?) {
        edit { $0.save(t, replacing: old, today: today) }
    }

    func toggleTask(_ t: TaskItem, _ day: Day) {
        guard t.kind == .manual else { return }
        let wasDone = book.isDone(t, day)
        edit { $0.toggle(t, day) }
        if wasDone { Haptic.tap() } else { finished(t, day) }
    }

    func setTask(_ id: String, _ day: Day, done: Bool) {
        guard let t = book.version(id, on: day), book.isDone(t, day) != done else { return }
        edit { $0.toggle(t, day) }
    }

    /// One more time from a widget, without sounds and confetti.
    func stepTask(_ id: String, _ day: Day) {
        guard let t = book.version(id, on: day) else { return }
        edit { $0.add(1, to: t, day) }
    }

    func countTask(_ t: TaskItem, _ delta: Int, _ day: Day) {
        let wasDone = book.isDone(t, day)
        edit { $0.add(delta, to: t, day) }
        if !wasDone && book.isDone(t, day) { finished(t, day) } else { Haptic.tap() }
    }

    func toggleSubtask(_ sub: String, of t: TaskItem, _ day: Day) {
        let wasDone = book.isDone(t, day)
        edit { $0.toggle(subtask: sub, of: t, day, autoComplete: Prefs.shared.subtasksFinish) }
        if !wasDone && book.isDone(t, day) { finished(t, day) } else { Haptic.tap() }
    }

    /// Feedback for a finished task; a full day gets confetti.
    private func finished(_ t: TaskItem, _ day: Day) {
        Haptic.success()
        Sound.play("tick")
        let p = progress(day)
        if day == today && p.total > 1 && p.done == p.total {
            Party.shared.start()
            Snack.shared.show(L("Все дела на сегодня сделаны!", "Everything is done for today!"), icon: "party.popper.fill")
        } else if t.repeats {
            let n = streak(t.id)
            if [7, 14, 30, 50, 100, 200, 365].contains(n) && t.rule.kind != .quota {
                Party.shared.start()
                Snack.shared.show(L("«\(t.title)»: \(n) \(plural(n, "день", "дня", "дней")) подряд!", "“\(t.title)”: \(n) days in a row!"), icon: "flame.fill")
            }
        }
    }

    func skipTask(_ t: TaskItem, _ day: Day, _ skip: Bool) {
        if skip {
            edit(L("Пропущено: \(t.title)", "Skipped: \(t.title)"), icon: "forward.fill") { $0.setSkip(t.id, day, true) }
        } else {
            edit { $0.setSkip(t.id, day, false) }
        }
        Haptic.tap()
    }

    func moveTask(_ t: TaskItem, from day: Day, to target: Day) {
        edit(L("Перенесено: \(Names.relative(target, today: today).lowercased())", "Moved: \(Names.relative(target, today: today).lowercased())"), icon: "arrow.right.circle.fill") {
            $0.move(t, from: day, to: target, today: today)
        }
        Haptic.firm()
    }

    func moveTasks(_ list: [TaskItem], from day: Day, to target: Day) {
        guard !list.isEmpty else { return }
        edit(countText(list.count, "задача перенесена", "задачи перенесены", "задач перенесено", "task moved", "tasks moved"), icon: "arrow.right.circle.fill") { book in
            for t in list { book.move(t, from: t.repeats ? day : t.from, to: target, today: today) }
        }
        Haptic.firm()
    }

    func deleteTask(_ t: TaskItem) {
        edit(L("Удалено: \(t.title)", "Deleted: \(t.title)"), icon: "trash.fill") { $0.delete(t.id) }
        Haptic.warning()
    }

    func deleteTasks(_ list: [TaskItem]) {
        edit(countText(list.count, "задача удалена", "задачи удалены", "задач удалено", "task deleted", "tasks deleted"), icon: "trash.fill") { book in
            for t in list { book.delete(t.id) }
        }
        Haptic.warning()
    }

    func endTask(_ t: TaskItem, from day: Day) {
        edit(L("Завершено: \(t.title)", "Ended: \(t.title)"), icon: "archivebox.fill") { $0.end(t.id, from: day) }
        Haptic.firm()
    }

    func restoreTask(_ id: String) {
        edit { $0.restore(id, on: today) }
        Haptic.success()
    }

    func duplicateTask(_ t: TaskItem, on day: Day) {
        var copy = t
        copy.id = Ids.new()
        copy.from = day
        copy.anchor = day
        copy.carried = 0
        if t.repeats { copy.until = t.until }
        copy.subtasks = t.subtasks.map { Subtask(title: $0.title) }
        edit(L("Создана копия", "Duplicated"), icon: "plus.square.on.square") { $0.save(copy, replacing: nil, today: today) }
    }

    func setPriority(_ list: [TaskItem], _ p: TaskPriority) {
        edit { book in
            for t in list {
                var n = t
                n.priority = p
                if n.repeats && n.from < today { n.from = today }
                book.save(n, replacing: t, today: today)
            }
        }
    }

    func setList(_ list: [TaskItem], _ id: String?) {
        edit { book in
            for t in list {
                var n = t
                n.list = id
                if n.repeats && n.from < today { n.from = today }
                book.save(n, replacing: t, today: today)
            }
        }
    }

    func setOrder(_ ids: [String]) { edit { $0.setOrder(ids) } }
    func addFocus(_ seconds: Int, _ id: String, _ day: Day) { edit { $0.addFocus(seconds, id, day) } }
    func saveList(_ l: TaskList) { edit { $0.saveList(l) } }
    func deleteList(_ l: TaskList) { edit(L("Список удалён", "List deleted"), icon: "trash.fill") { $0.deleteList(l.id, today: today) } }
    func saveTemplate(_ t: TaskItem) { edit { $0.saveTemplate(t) }; Snack.shared.show(L("Шаблон сохранён", "Template saved"), icon: "doc.badge.plus") }
    func deleteTemplate(_ id: String) { edit { $0.deleteTemplate(id) } }

    // MARK: Journal and meditation

    func setNote(_ day: Day, _ text: String) { if book.note(day) != text { edit { $0.setNote(day, text) } } }
    func setMood(_ day: Day, _ mood: DayMood) { edit { $0.setMood(day, mood) } }
    func addMeditation(end: Date, seconds: Int) { edit { $0.addSession(end: end, seconds: seconds) } }

    // MARK: Order and groups

    func sorted(_ items: [TaskItem], _ day: Day) -> [TaskItem] {
        let order = book.order
        func rank(_ t: TaskItem) -> Double { order[t.id] ?? 1e6 }
        let mode = Prefs.shared.taskSort
        return items.sorted { a, b in
            if mode == "manual" {
                if rank(a) != rank(b) { return rank(a) < rank(b) }
            } else if mode == "priority" {
                if a.priority != b.priority { return a.priority > b.priority }
            }
            let ta = a.time ?? 2000, tb = b.time ?? 2000
            if ta != tb { return ta < tb }
            if a.priority != b.priority { return a.priority > b.priority }
            if rank(a) != rank(b) { return rank(a) < rank(b) }
            return (a.title, a.id) < (b.title, b.id)
        }
    }

    /// Unfinished tasks of a day in sections, the way the user chose.
    func taskSections(_ day: Day, filter: String? = nil) -> (open: [TaskSection], done: [TaskItem]) {
        let all = tasks(on: day).filter { filter == nil || $0.list == filter }
        let done = sorted(all.filter { book.isDone($0, day) || book.state($0.id, day).skip }, day)
        let open = sorted(all.filter { !book.isDone($0, day) && !book.state($0.id, day).skip }, day)
        var out: [TaskSection] = []
        func add(_ id: String, _ title: String, _ icon: String, _ color: String, _ items: [TaskItem]) {
            if !items.isEmpty { out.append(TaskSection(id: id, title: title, icon: icon, color: color, items: items)) }
        }
        switch Prefs.shared.taskGroup {
        case "time":
            add("morning", L("Утро", "Morning"), "sunrise.fill", "#FF9F0A", open.filter { ($0.time ?? 9999) < 12 * 60 })
            add("noon", L("День", "Afternoon"), "sun.max.fill", "#FFD60A", open.filter { (12 * 60..<18 * 60).contains($0.time ?? 9999) })
            add("evening", L("Вечер", "Evening"), "moon.stars.fill", "#5E5CE6", open.filter { (18 * 60..<24 * 60).contains($0.time ?? 9999) })
            add("any", L("В течение дня", "Any time"), "circle.dotted", "#8E8E93", open.filter { $0.time == nil })
        case "list":
            for l in book.lists { add(l.id, l.name, l.icon, l.color, open.filter { $0.list == l.id }) }
            let known = Set(book.lists.map(\.id))
            add("none", L("Без списка", "No list"), "sf:tray.fill", "#8E8E93", open.filter { $0.list == nil || !known.contains($0.list ?? "") })
        case "priority":
            add("p3", L("Важные", "High priority"), "exclamationmark.3", "#FF453A", open.filter { $0.priority == .high })
            add("p2", L("Средний приоритет", "Medium priority"), "exclamationmark.2", "#FF9F0A", open.filter { $0.priority == .medium })
            add("p1", L("Низкий приоритет", "Low priority"), "exclamationmark", "#0A84FF", open.filter { $0.priority == .low })
            add("p0", L("Остальные", "Other"), "circle", "#8E8E93", open.filter { $0.priority == .none })
        default:
            add("all", L("Задачи", "Tasks"), "checklist", "#0A84FF", open)
        }
        return (out, done)
    }

    /// The day a task is due next, for lists that are not tied to one day.
    func nextDay(_ t: TaskItem) -> Day {
        if !t.repeats { return t.from }
        var d = max(today, t.from)
        for _ in 0..<800 {
            if let v = book.version(t.id, on: d), v.falls(on: d) { return d }
            d = d + 1
        }
        return t.from
    }

    func list(_ id: String?) -> TaskList? { id.flatMap { id in book.lists.first { $0.id == id } } }

    /// An empty task for the editor.
    func blankTask(_ day: Day, list id: String? = nil) -> TaskItem {
        var t = TaskItem(on: day)
        t.alerts = [Prefs.shared.defaultAlert]
        t.list = id
        if let l = list(id) { t.color = l.color; t.icon = l.icon }
        return t
    }

    /// Builds a task from the one-line field.
    func quickTask(_ q: QuickAdd, day: Day, list: String?) -> TaskItem {
        var t = TaskItem(title: q.title, on: q.day ?? day, rule: q.rule ?? .once)
        if let rule = q.rule, rule.kind == .week, q.day == nil {
            // Start on the first day the rule falls on.
            var d = day
            for _ in 0..<7 where !rule.falls(on: d, anchor: d) { d = d + 1 }
            t.from = d
            t.anchor = d
        }
        t.time = q.time
        t.priority = q.priority
        t.length = q.length
        t.goal = q.goal
        t.alerts = [Prefs.shared.defaultAlert]
        t.list = list
        for tag in q.tags {
            if let l = book.lists.first(where: { $0.name.lowercased() == tag.lowercased() }) { t.list = l.id } else { t.tags.append(tag) }
        }
        if let l = self.list(t.list) { t.color = l.color; t.icon = l.icon }
        return t
    }
}

extension TaskItem {
    /// "18:00 · 30 мин · каждый день"
    func details(showRule: Bool = true) -> String {
        var parts: [String] = []
        if let time {
            parts.append(length.map { "\(Clock.text(time))–\(Clock.text(time + $0))" } ?? Clock.text(time))
        } else if let length {
            parts.append(Fmt.duration(minutes: length))
        }
        if showRule && repeats { parts.append(rule.text) }
        if isAuto { parts.append(kind == .journal ? L("отметится, когда напишешь", "done when you write") : L("отметится после сеанса", "done after a session")) }
        return parts.joined(separator: " · ")
    }
}
