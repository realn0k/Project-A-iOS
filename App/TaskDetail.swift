import Charts
import SwiftUI

/// Card of one task on one day, with statistics when it repeats.
struct TaskDetail: View {
    var id: String
    @State var day: Day
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var editing: TaskItem?
    @State private var removing: TaskItem?

    var body: some View {
        NavigationStack {
            Group {
                if let task = store.book.version(id, on: day) ?? store.book.latest(id) {
                    ScrollView {
                        VStack(spacing: 14) {
                            head(task).staggered(0)
                            if task.counts { counter(task).staggered(1) }
                            if !task.subtasks.isEmpty { steps(task).staggered(1) }
                            facts(task).staggered(2)
                            if !task.note.isEmpty { note(task).staggered(3) }
                            if task.repeats {
                                HabitStats(task: task, day: $day).staggered(4)
                            }
                            actions(task).staggered(5)
                        }
                        .padding(.horizontal)
                        .padding(.bottom, 40)
                    }
                    .page("", tint: Color(hex: task.color), inline: true)
                    .toolbar { tools(task) }
                } else {
                    EmptyState(icon: "trash", title: L("Задача удалена", "The task was deleted"), button: L("Закрыть", "Close")) { dismiss() }
                }
            }
        }
        .sheetStyle([.medium, .large])
        .sheet(item: $editing) { TaskEditor(task: $0, old: $0, day: day) }
        .taskDeletion($removing, day: day) { dismiss() }
    }

    @ToolbarContentBuilder
    private func tools(_ task: TaskItem) -> some ToolbarContent {
        CloseButton()
        ToolbarItem(placement: .primaryAction) {
            Menu {
                TaskMenu(task: task, day: day, edit: { editing = task }, remove: {
                    if task.repeats { removing = task } else { Motion.run { store.deleteTask(task) }; dismiss() }
                })
            } label: { Image(systemName: "ellipsis.circle") }
        }
        ToolbarItem(placement: .primaryAction) { Button(L("Изменить", "Edit")) { editing = task }.fontWeight(.semibold) }
    }

    private func head(_ task: TaskItem) -> some View {
        let done = store.book.isDone(task, day)
        let state = store.book.state(id, day)
        let color = Color(hex: task.color)
        return HStack(alignment: .center, spacing: 15) {
            IconBadge(icon: task.icon, color: task.color, size: 58)
            VStack(alignment: .leading, spacing: 4) {
                Text(task.title).font(.title2.weight(.bold)).fixedSize(horizontal: false, vertical: true)
                Text(when(task, done, state)).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 6)
            Button {
                switch task.kind {
                case .journal: dismiss(); later { Router.shared.sheet = .journal(day) }
                case .meditation: dismiss(); later { Router.shared.sheet = .meditation }
                case .manual: Motion.run { if state.skip { store.skipTask(task, day, false) } else { store.toggleTask(task, day) } }
                }
            } label: {
                CheckCircle(done: done, fraction: store.book.fraction(task, day), color: color, size: 46, skipped: state.skip && !done)
            }
            .buttonStyle(.press)
            .accessibilityLabel(done ? L("Снять отметку", "Mark as not done") : L("Отметить выполненной", "Mark as done"))
        }
        .padding(.top, 4)
    }

    /// The sheet has to close before another one opens.
    private func later(_ action: @escaping () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: action) }

    private func when(_ task: TaskItem, _ done: Bool, _ state: TaskState) -> String {
        var out = Names.relative(day, today: store.today)
        if done, let at = state.at {
            let d = Date(timeIntervalSince1970: at)
            out += L(", сделано в \(Clock.text(Clock.minutes(of: d)))", ", done at \(Clock.text(Clock.minutes(of: d)))")
        } else if done {
            out += L(", сделано", ", done")
        } else if state.skip {
            out += L(", пропущено", ", skipped")
        } else if let t = task.time {
            out += L(" в \(Clock.text(t))", " at \(Clock.text(t))")
        }
        return out
    }

    private func counter(_ task: TaskItem) -> some View {
        let n = store.book.state(id, day).count
        let color = Color(hex: task.color)
        return Card {
            HStack(spacing: 18) {
                ZStack {
                    Ring(value: Double(n) / Double(max(1, task.goal)), color: color, width: 9)
                    Rolling(text: "\(n)", value: Double(n)).font(.title2.weight(.bold))
                }
                .frame(width: 82, height: 82)
                VStack(alignment: .leading, spacing: 9) {
                    Text(L("из \(task.goal) \(task.unit)", "of \(task.goal) \(task.unit)")).font(.subheadline).foregroundStyle(.secondary)
                    HStack(spacing: 9) {
                        step("minus", -1, task)
                        step("plus", 1, task)
                        if task.goal >= 20 { Chip(text: "+10", color: color) { Motion.run { store.countTask(task, 10, day) } } }
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func step(_ icon: String, _ delta: Int, _ task: TaskItem) -> some View {
        Button { Motion.run { store.countTask(task, delta, day) } } label: {
            Image(systemName: icon).font(.title3.weight(.bold)).frame(width: 52, height: 42).background(Color.raised, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        }
        .buttonStyle(.press)
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(delta > 0 ? L("Добавить", "Add") : L("Убавить", "Remove"))
    }

    private func steps(_ task: TaskItem) -> some View {
        let subs = store.book.state(id, day).subs
        let n = task.subtasks.filter { subs.contains($0.id) }.count
        return Card {
            VStack(alignment: .leading, spacing: 13) {
                HStack {
                    Text(L("Пункты", "Steps")).font(.headline)
                    Spacer()
                    Rolling(text: "\(n)/\(task.subtasks.count)", value: Double(n)).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                }
                Bar(value: Double(n) / Double(task.subtasks.count), color: Color(hex: task.color), height: 6)
                ForEach(task.subtasks) { s in
                    let on = subs.contains(s.id)
                    Button { Motion.run { store.toggleSubtask(s.id, of: task, day) } } label: {
                        HStack(spacing: 11) {
                            CheckCircle(done: on, color: Color(hex: task.color), size: 23)
                            Text(s.title).strikethrough(on).foregroundStyle(on ? .secondary : .primary).multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func facts(_ task: TaskItem) -> some View {
        let state = store.book.state(id, day)
        return Card(padding: 14) {
            VStack(alignment: .leading, spacing: 11) {
                fact("repeat", L("Повтор", "Repeat"), task.rule.text)
                if let t = task.time { fact("clock", L("Время", "Time"), task.length.map { "\(Clock.text(t))–\(Clock.text(t + $0))" } ?? Clock.text(t)) }
                if task.time == nil, let l = task.length { fact("hourglass", L("Длительность", "Length"), Fmt.duration(minutes: l)) }
                if task.time != nil && !task.alerts.isEmpty { fact("bell", L("Напомню", "Reminders"), task.alerts.map(alertText).joined(separator: ", ")) }
                if task.nag > 0 { fact("bell.and.waves.left.and.right", L("Повторно", "Again"), L("каждые \(task.nag) мин", "every \(task.nag) min")) }
                if task.priority != .none { fact("exclamationmark.circle", L("Приоритет", "Priority"), task.priority.title) }
                if let l = store.list(task.list) { fact("folder", L("Список", "List"), l.name) }
                if !task.tags.isEmpty { fact("tag", L("Метки", "Tags"), task.tags.map { "#" + $0 }.joined(separator: " ")) }
                if state.focus > 0 { fact("scope", L("В фокусе", "Focused"), Fmt.duration(minutes: max(1, state.focus / 60))) }
                if task.carried > 0 { fact("arrow.uturn.right", L("Переносилась", "Carried over"), countText(task.carried, "день", "дня", "дней", "day", "days")) }
                if let until = task.until, task.repeats { fact("flag.checkered", L("До", "Until"), Names.dayMonth(until, today: store.today)) }
            }
        }
    }

    private func alertText(_ m: Int) -> String { m == 0 ? L("вовремя", "on time") : L("за \(Fmt.duration(minutes: m))", "\(Fmt.duration(minutes: m)) before") }

    private func fact(_ icon: String, _ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: icon).font(.footnote).foregroundStyle(.secondary).frame(width: 20)
            Text(title).foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text(value).multilineTextAlignment(.trailing)
        }
        .font(.subheadline)
    }

    private func note(_ task: TaskItem) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 7) {
                Text(L("Заметка", "Note")).font(.headline)
                Text(linked(task.note)).textSelection(.enabled).tint(.accent)
            }
        }
    }

    /// Links in the note can be opened.
    private func linked(_ text: String) -> AttributedString {
        var out = AttributedString(text)
        guard let finder = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue | NSTextCheckingResult.CheckingType.phoneNumber.rawValue) else { return out }
        for m in finder.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let r = Range(m.range, in: text), let from = AttributedString.Index(r.lowerBound, within: out), let to = AttributedString.Index(r.upperBound, within: out) else { continue }
            if let url = m.url ?? m.phoneNumber.flatMap({ URL(string: "tel:" + $0.filter { "+0123456789".contains($0) }) }) { out[from..<to].link = url }
        }
        return out
    }

    private func actions(_ task: TaskItem) -> some View {
        HStack(spacing: 10) {
            if task.kind == .manual && !store.book.isDone(task, day) {
                Button { dismiss(); later { Router.shared.sheet = .focus(task.id) } } label: { Label(L("Фокус", "Focus"), systemImage: "scope") }.buttonStyle(MainButton(color: Color(hex: task.color)))
                Button { Motion.run { store.moveTask(task, from: day, to: max(day, store.today) + 1) }; dismiss() } label: { Label(L("На завтра", "Tomorrow"), systemImage: "arrow.right") }.buttonStyle(MainButton(color: .warn, filled: false))
            }
            if store.book.isEnded(task.id, today: store.today) && task.repeats {
                Button { Motion.run { store.restoreTask(task.id) } } label: { Label(L("Вернуть из архива", "Bring back"), systemImage: "arrow.uturn.backward") }.buttonStyle(MainButton())
            }
        }
    }
}

/// Streaks, year map and weekday chart of a habit.
struct HabitStats: View {
    var task: TaskItem
    @Binding var day: Day
    @Environment(Store.self) private var store

    var body: some View {
        let book = store.book, today = store.today
        let streak = book.streak(task.id, today: today)
        let month = book.totals(task.id, from: today - 29, to: today, today: today)
        let first = book.firstDay(task.id) ?? today
        let all = book.totals(task.id, from: first, to: today, today: today)
        let weekly = task.rule.kind == .quota
        let color = Color(hex: task.color)
        VStack(spacing: 14) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                StatTile(title: L("Серия", "Streak"), value: "\(streak.current)", icon: "flame.fill", color: .warn, note: weekly ? L("недель подряд", "weeks in a row") : L("раз подряд", "in a row"))
                StatTile(title: L("Лучшая серия", "Best streak"), value: "\(streak.best)", icon: "trophy.fill", color: .init(hex: "#FFD60A"))
                StatTile(title: L("За 30 дней", "Last 30 days"), value: weekly ? "\(month.done)" : percent(month), icon: "calendar", color: color, note: weekly ? L("выполнений", "times done") : L("\(month.done) из \(month.due)", "\(month.done) of \(month.due)"))
                StatTile(title: L("Всего", "Total"), value: "\(all.done)", icon: "checkmark.seal.fill", color: .good, note: L("с \(Names.dayMonth(first, today: today))", "since \(Names.dayMonth(first, today: today))"))
            }
            Card {
                VStack(alignment: .leading, spacing: 11) {
                    Text(L("Год", "Year")).font(.headline)
                    HeatMap(from: max(first, today - 364) - 1, to: today, color: color, value: { d in
                        switch book.status(task.id, d) {
                        case .notDue: return nil
                        case .done: return 1
                        case .partial(let f): return f * 0.7
                        case .open: return 0
                        case .skipped: return nil
                        }
                    }, tap: { d in
                        Haptic.select()
                        Motion.run { day = d }
                    })
                    HStack {
                        Text(Names.dayMonth(day, today: today)).font(.subheadline.weight(.semibold)).contentTransition(.numericText())
                        Spacer()
                        if day <= today, let t = book.version(task.id, on: day), t.falls(on: day), t.kind == .manual {
                            Button(book.isDone(t, day) ? L("Снять отметку", "Undo") : L("Отметить", "Mark done")) { Motion.run { store.toggleTask(t, day) } }.font(.subheadline.weight(.semibold))
                        }
                    }
                }
            }
            if all.due >= 7 && !weekly { weekdays(book, first, today, color) }
        }
    }

    private func percent(_ v: (done: Int, due: Int)) -> String { v.due == 0 ? "—" : "\(Int((Double(v.done) / Double(v.due) * 100).rounded()))%" }

    private struct Column: Identifiable {
        var id: Int
        var share: Double
    }

    private func weekdays(_ book: TaskBook, _ first: Day, _ today: Day, _ color: Color) -> some View {
        var done = [Int](repeating: 0, count: 7), due = [Int](repeating: 0, count: 7)
        var d = max(first, today - 364)
        while d <= today {
            switch book.status(task.id, d) {
            case .done: done[d.weekday] += 1; due[d.weekday] += 1
            case .open, .partial: if d < today { due[d.weekday] += 1 }
            default: break
            }
            d = d + 1
        }
        let columns = (0..<7).map { Column(id: $0, share: due[$0] == 0 ? 0 : Double(done[$0]) / Double(due[$0])) }
        return Card {
            VStack(alignment: .leading, spacing: 11) {
                Text(L("По дням недели", "By weekday")).font(.headline)
                Chart(columns) { c in
                    BarMark(x: .value("day", Names.weekdaysShort[c.id]), y: .value("share", c.share), width: .ratio(0.55))
                        .foregroundStyle(color.gradient)
                        .cornerRadius(6)
                        .annotation(position: .top) { if due[c.id] > 0 { Text("\(Int((c.share * 100).rounded()))").font(.caption2).foregroundStyle(.secondary) } }
                }
                .chartYScale(domain: 0...1.12)
                .chartYAxis(.hidden)
                .frame(height: 130)
            }
        }
    }
}
