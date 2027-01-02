import SwiftUI

struct TasksScreen: View {
    enum Mode: String, CaseIterable, Identifiable {
        case day, plan, lists, stats
        var id: String { rawValue }
        var title: String {
            switch self {
            case .day: return L("День", "Day")
            case .plan: return L("План", "Plan")
            case .lists: return L("Списки", "Lists")
            case .stats: return L("Статистика", "Stats")
            }
        }
        var icon: String {
            switch self {
            case .day: return "checklist"
            case .plan: return "calendar"
            case .lists: return "folder.fill"
            case .stats: return "chart.bar.fill"
            }
        }
    }

    @Environment(Store.self) private var store
    @State private var mode: Mode = .day
    @State private var searching = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Segments(items: Mode.allCases, selection: $mode, title: { $0.title }, icon: { $0.icon }).padding(.horizontal).padding(.vertical, 6)
                Group {
                    switch mode {
                    case .day: TaskDayView()
                    case .plan: TaskPlanView(open: { day in Router.shared.taskDay = day; Motion.run { mode = .day } })
                    case .lists: TaskListsView()
                    case .stats: TaskStatsView()
                    }
                }
                .id(mode)
                .transition(Motion.swap)
            }
            .page(L("Задачи", "Tasks"), inline: true)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { searching = true } label: { Image(systemName: "magnifyingglass") }.accessibilityLabel(L("Поиск", "Search"))
                }
                ToolbarItem(placement: .topBarTrailing) { TasksMenu() }
            }
            .sheet(isPresented: $searching) { TaskSearchView() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .tabTapped)) { note in
            if note.object as? String == TabID.tasks.rawValue { Motion.run { mode = .day; Router.shared.taskDay = store.today } }
        }
    }
}

/// Animated switch between views of a tab.
struct Segments<Item: Identifiable & Hashable>: View {
    var items: [Item]
    @Binding var selection: Item
    var title: (Item) -> String
    var icon: ((Item) -> String)?
    @Namespace private var space

    var body: some View {
        HStack(spacing: 4) {
            ForEach(items) { item in
                let on = item == selection
                Button {
                    Haptic.select()
                    Motion.run(Motion.spring) { selection = item }
                } label: {
                    HStack(spacing: 5) {
                        if let icon { Image(systemName: icon(item)).font(.caption.weight(.bold)) }
                        if on || icon == nil || items.count < 4 { Text(title(item)).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75) }
                    }
                    .foregroundStyle(on ? Color.white : .secondary)
                    .frame(maxWidth: on || icon == nil ? .infinity : nil)
                    .padding(.horizontal, on ? 10 : 15)
                    .padding(.vertical, 9)
                    .background { if on { Capsule().fill(Color.accent.gradient).matchedGeometryEffect(id: "on", in: space) } }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(title(item))
                .accessibilityIdentifier("seg.\(item.id)")
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Color.card, in: Capsule())
        .overlay(Capsule().strokeBorder(Color.line, lineWidth: 1))
    }
}

private struct TasksMenu: View {
    @Environment(Prefs.self) private var prefs

    var body: some View {
        @Bindable var prefs = prefs
        Menu {
            Section {
                Button(L("Новая задача", "New task"), systemImage: "plus") { Router.shared.sheet = .newTask(Store.shared.blankTask(Router.shared.taskDay)) }
                Button(L("Наборы и шаблоны", "Sets and templates"), systemImage: "square.stack.3d.up") { Router.shared.sheet = .templates }
                Button(L("Таймер фокуса", "Focus timer"), systemImage: "scope") { Router.shared.sheet = .focus(nil) }
                Button(L("Подвести итоги дня", "Review the day"), systemImage: "moon.stars") { Router.shared.sheet = .review(Router.shared.taskDay) }
            }
            Picker(L("Группировать", "Group by"), systemImage: "rectangle.3.group", selection: $prefs.taskGroup) {
                Text(L("По времени дня", "Time of day")).tag("time")
                Text(L("По спискам", "Lists")).tag("list")
                Text(L("По важности", "Priority")).tag("priority")
                Text(L("Не группировать", "No groups")).tag("none")
            }
            .pickerStyle(.menu)
            Picker(L("Порядок", "Order"), systemImage: "arrow.up.arrow.down", selection: $prefs.taskSort) {
                Text(L("По времени", "By time")).tag("auto")
                Text(L("По важности", "By priority")).tag("priority")
                Text(L("Вручную", "Manual")).tag("manual")
            }
            .pickerStyle(.menu)
            Toggle(L("Показывать сделанные", "Show finished"), systemImage: "checkmark.circle", isOn: $prefs.showDone)
            Toggle(L("Компактные строки", "Compact rows"), systemImage: "rectangle.compress.vertical", isOn: $prefs.compactTasks)
            Divider()
            Button(L("Все настройки", "All settings"), systemImage: "gearshape") { Router.shared.sheet = .settings }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .accessibilityLabel(L("Действия", "Actions"))
    }
}

// MARK: Day

struct TaskDayView: View {
    @Environment(Store.self) private var store
    @Environment(Prefs.self) private var prefs
    @State private var router = Router.shared
    @State private var selecting = false
    @State private var picked: Set<String> = []
    @State private var editing: TaskItem?
    @State private var removing: TaskItem?
    @State private var showDone = true

    private var day: Day { router.taskDay }

    var body: some View {
        let parts = store.taskSections(day)
        List {
            WeekStrip(day: $router.taskDay, progress: { d in
                let p = store.progress(d)
                return p.total == 0 ? nil : Double(p.done) / Double(p.total)
            })
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
            Group {
                DayHeader(day: day, selecting: $selecting, picked: $picked)
                if day == store.today { OverdueCard() }
                ForEach(parts.open) { section in
                    if prefs.taskGroup != "none" { sectionHeader(section) }
                    ForEach(section.items) { row($0) }
                        .onMove { from, to in reorder(parts.open, section, from, to) }
                }
                if parts.open.isEmpty && parts.done.isEmpty { empty } else if parts.open.isEmpty { allDone }
                if prefs.showDone && !parts.done.isEmpty { finished(parts.done) }
                DayExtras(day: day)
                Color.clear.frame(height: 130)
            }
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
        }
        .listStyle(.plain)
        .environment(\.defaultMinListRowHeight, 0)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .animation(Motion.spring, value: parts.open.flatMap(\.items).map(\.id))
        .animation(Motion.spring, value: parts.done.map(\.id))
        .overlay(alignment: .bottom) {
            if selecting { SelectionBar(picked: $picked, selecting: $selecting, day: day) } else { QuickAddBar(day: day) }
        }
        .sheet(item: $editing) { TaskEditor(task: $0, old: $0, day: day) }
        .taskDeletion($removing, day: day)
    }

    private func row(_ t: TaskItem) -> some View {
        DayTask(task: t, day: day, selecting: selecting, picked: $picked, editing: $editing, removing: $removing)
            .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.95)), removal: .opacity))
    }

    private func reorder(_ all: [TaskSection], _ section: TaskSection, _ from: IndexSet, _ to: Int) {
        var items = section.items.map(\.id)
        items.move(fromOffsets: from, toOffset: to)
        prefs.taskSort = "manual"
        store.setOrder(all.flatMap { $0.id == section.id ? items : $0.items.map(\.id) })
        Haptic.firm()
    }

    private func sectionHeader(_ s: TaskSection) -> some View {
        HStack(spacing: 7) {
            IconView(icon: s.icon, size: 12, color: Color(hex: s.color))
            Text(s.title).font(.subheadline.weight(.semibold))
            Text("\(s.items.count)").font(.caption.weight(.semibold)).foregroundStyle(.secondary).monospacedDigit().contentTransition(.numericText())
            Spacer()
        }
        .padding(.top, 8)
        .padding(.leading, 4)
    }

    @ViewBuilder
    private func finished(_ list: [TaskItem]) -> some View {
        Button {
            Haptic.select()
            Motion.run { showDone.toggle() }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: "checkmark.circle.fill").font(.caption).foregroundStyle(Color.good)
                Text(L("Сделано", "Done")).font(.subheadline.weight(.semibold))
                Text("\(list.count)").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
                Image(systemName: "chevron.down").font(.caption.weight(.bold)).foregroundStyle(.secondary).rotationEffect(.degrees(showDone ? 0 : -90))
            }
            .padding(.top, 8)
            .padding(.leading, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        if showDone { ForEach(list) { row($0) } }
    }

    private var empty: some View {
        EmptyState(icon: "checklist", title: day == store.today ? L("На сегодня дел нет", "Nothing for today") : L("Дел нет", "Nothing here"),
                   text: L("Напиши задачу внизу: «Зарядка каждый день в 7:30» — дату, время и повтор я пойму сам.", "Type below, like “Run every mon at 7am”. Date, time and repeat are understood."),
                   button: L("Выбрать готовый набор", "Pick a ready-made set")) { router.sheet = .templates }
    }

    private var allDone: some View {
        HStack(spacing: 12) {
            Image(systemName: "party.popper.fill").font(.title2).foregroundStyle(Color.good.gradient).symbolEffect(.bounce, value: day)
            VStack(alignment: .leading, spacing: 2) {
                Text(L("Всё сделано", "All done")).font(.headline)
                Text(day == store.today ? L("Можно отдыхать или взять что-нибудь с завтра.", "Rest, or take something from tomorrow.") : L("День закрыт полностью.", "The day is complete.")).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(15)
        .background(Color.good.opacity(0.12), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .transition(Motion.pop)
    }
}

/// A task in the list of a day with its swipes and its menu. It is a view of its own, because every
/// part written right into the list makes the type of the whole list longer, and iOS needs seconds
/// to put such a type together when the tab opens.
private struct DayTask: View {
    var task: TaskItem
    var day: Day
    var selecting: Bool
    @Binding var picked: Set<String>
    @Binding var editing: TaskItem?
    @Binding var removing: TaskItem?
    @Environment(Store.self) private var store
    @Environment(Prefs.self) private var prefs

    private struct Swipe: Identifiable {
        var id: String
        var title: String
        var icon: String
        var color: Color
        var run: () -> Void
    }

    var body: some View {
        TaskRow(task: task, day: day, selecting: selecting, picked: selecting && picked.contains(task.id), open: tap)
            .swipeActions(edge: .leading, allowsFullSwipe: true) { buttons([prefs.swipeRight]) }
            .swipeActions(edge: .trailing, allowsFullSwipe: true) { buttons([prefs.swipeLeft] + ["edit", "delete"].filter { $0 != prefs.swipeLeft }) }
            .contextMenu { TaskMenu(task: task, day: day, edit: { editing = task }, remove: remove) }
    }

    private func buttons(_ kinds: [String]) -> some View {
        ForEach(selecting ? [] : kinds.compactMap(swipe)) { s in
            Button(s.title, systemImage: s.icon, action: s.run).tint(s.color)
        }
    }

    private func swipe(_ kind: String) -> Swipe? {
        let later = day > store.today
        switch kind {
        case "done" where task.kind == .manual:
            let done = store.book.isDone(task, day)
            return Swipe(id: kind, title: done ? L("Снять", "Undo") : L("Готово", "Done"), icon: done ? "arrow.uturn.backward" : "checkmark", color: .good) { Motion.run { store.toggleTask(task, day) } }
        case "tomorrow":
            return Swipe(id: kind, title: later ? L("Сегодня", "Today") : L("Завтра", "Tomorrow"), icon: "arrow.right", color: .warn) { Motion.run { store.moveTask(task, from: day, to: later ? store.today : store.today + 1) } }
        case "skip":
            return Swipe(id: kind, title: L("Пропуск", "Skip"), icon: "forward.fill", color: .gray) { Motion.run { store.skipTask(task, day, true) } }
        case "focus":
            return Swipe(id: kind, title: L("Фокус", "Focus"), icon: "scope", color: .indigo) { Router.shared.sheet = .focus(task.id) }
        case "edit":
            return Swipe(id: kind, title: L("Изменить", "Edit"), icon: "pencil", color: .accent) { editing = task }
        case "delete":
            return Swipe(id: kind, title: L("Удалить", "Delete"), icon: "trash", color: .bad, run: remove)
        default: return nil
        }
    }

    private func tap() {
        guard selecting else { Router.shared.sheet = .task(task.id, day); return }
        Haptic.select()
        Motion.run(Motion.snappy) { if picked.remove(task.id) == nil { picked.insert(task.id) } }
    }

    private func remove() { if task.repeats { removing = task } else { Motion.run { store.deleteTask(task) } } }
}

private struct DayHeader: View {
    var day: Day
    @Binding var selecting: Bool
    @Binding var picked: Set<String>
    @Environment(Store.self) private var store
    @State private var choosing = false

    var body: some View {
        let p = store.progress(day)
        HStack(spacing: 14) {
            Button { choosing = true } label: {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(Names.relative(day, today: store.today)).font(.title2.weight(.bold)).contentTransition(.numericText())
                        Image(systemName: "chevron.down").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                    }
                    Text("\(Names.weekdays[day.weekday]), \(Names.dayMonth(day, today: store.today))").font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.plain)
            Spacer()
            if day != store.today {
                Button { Motion.run { Router.shared.taskDay = store.today } } label: { Image(systemName: "arrow.uturn.backward").font(.subheadline.weight(.bold)).frame(width: 36, height: 36).background(Color.raised, in: Circle()) }
                    .buttonStyle(.press).transition(Motion.pop).accessibilityLabel(L("К сегодняшнему дню", "Back to today"))
            }
            Button {
                Haptic.select()
                Motion.run { selecting.toggle(); picked = [] }
            } label: { Image(systemName: selecting ? "xmark" : "checkmark.circle.badge.plus").font(.subheadline.weight(.bold)).contentTransition(.symbolEffect(.replace)).frame(width: 36, height: 36).background(Color.raised, in: Circle()) }
                .buttonStyle(.press)
                .accessibilityLabel(L("Выбрать несколько", "Select several"))
            if p.total > 0 {
                ZStack {
                    Ring(value: Double(p.done) / Double(p.total), color: p.done == p.total ? .good : .accent, width: 5)
                    Rolling(text: "\(p.done)/\(p.total)", value: Double(p.done)).font(.caption2.weight(.bold))
                }
                .frame(width: 48, height: 48)
                .accessibilityElement()
                .accessibilityLabel(L("Сделано \(p.done) из \(p.total)", "\(p.done) of \(p.total) done"))
            }
        }
        .padding(.vertical, 4)
        .sheet(isPresented: $choosing) {
            DatePicker("", selection: Binding(get: { day.at(minutes: 720) }, set: { d in Motion.run { Router.shared.taskDay = Day(d) }; choosing = false }), displayedComponents: .date)
                .datePickerStyle(.graphical)
                .environment(\.calendar, Day.calendar)
                .environment(\.locale, Locale(identifier: Lang.english ? "en" : "ru"))
                .padding()
                .sheetStyle([.height(440)])
        }
    }
}

private struct OverdueCard: View {
    @Environment(Store.self) private var store
    @State private var open = false

    var body: some View {
        let late = store.overdue
        if !late.isEmpty {
            VStack(alignment: .leading, spacing: 11) {
                Button { Motion.run { open.toggle() } } label: {
                    HStack {
                        Label(countText(late.count, "просроченная задача", "просроченные задачи", "просроченных задач", "overdue task", "overdue tasks"), systemImage: "clock.badge.exclamationmark.fill").font(.subheadline.weight(.semibold)).foregroundStyle(Color.warn)
                        Spacer()
                        Image(systemName: "chevron.down").font(.caption.weight(.bold)).foregroundStyle(.secondary).rotationEffect(.degrees(open ? 180 : 0))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if open {
                    ForEach(late) { t in
                        TaskRow(task: t, day: t.from, showDate: true) { Router.shared.sheet = .task(t.id, t.from) }
                    }
                }
                HStack(spacing: 9) {
                    Button(L("Перенести на сегодня", "Move to today")) { Motion.run { store.moveTasks(late, from: store.today, to: store.today) } }.buttonStyle(MainButton(color: .warn, filled: false))
                    if open { Button(L("Удалить все", "Delete all")) { Motion.run { store.deleteTasks(late) } }.buttonStyle(MainButton(color: .bad, filled: false)) }
                }
                .font(.subheadline)
            }
            .padding(14)
            .background(Color.warn.opacity(0.10), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .transition(Motion.pop)
        }
    }
}

/// Field at the bottom that understands plain phrases.
struct QuickAddBar: View {
    var day: Day
    var list: String?
    @Environment(Store.self) private var store
    @State private var text = ""
    /// What the phrase means, read once per letter and not each time the bar is drawn.
    @State private var parsed = QuickAdd()
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            if focused && !text.isEmpty && !parsed.isPlain { hints(parsed).transition(Motion.up) }
            HStack(spacing: 9) {
                HStack(spacing: 8) {
                    Image(systemName: "plus").font(.body.weight(.bold)).foregroundStyle(.accent)
                    TextField(L("Новая задача…", "New task…"), text: $text).focused($focused).submitLabel(.done).onSubmit { add(typed) }.accessibilityIdentifier("quick")
                    if !text.isEmpty {
                        Button { openEditor(typed) } label: { Image(systemName: "slider.horizontal.3").foregroundStyle(.secondary) }.buttonStyle(.plain).accessibilityLabel(L("Все параметры", "All options"))
                    }
                }
                .padding(.horizontal, 15)
                .padding(.vertical, 13)
                .background(Color.card, in: Capsule())
                .overlay(Capsule().strokeBorder(focused ? Color.accent.opacity(0.7) : .line, lineWidth: focused ? 1.5 : 1))
                Button {
                    if text.isEmpty { openEditor(typed) } else { add(typed) }
                } label: {
                    Image(systemName: text.isEmpty ? "square.and.pencil" : "arrow.up").font(.body.weight(.bold)).foregroundStyle(.white).contentTransition(.symbolEffect(.replace))
                        .frame(width: 48, height: 48).background(Color.accent.gradient, in: Circle())
                }
                .buttonStyle(.press)
                .accessibilityLabel(text.isEmpty ? L("Новая задача", "New task") : L("Добавить", "Add"))
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 8)
        .padding(.bottom, focused ? 8 : TabBar.height + 8)
        .background(alignment: .bottom) { LinearGradient(colors: [Color.page.opacity(0), Color.page.opacity(0.9)], startPoint: .top, endPoint: .center).ignoresSafeArea().allowsHitTesting(false) }
        .animation(Motion.snappy, value: text.isEmpty)
        .animation(Motion.snappy, value: focused)
        .animation(Motion.snappy, value: parsed)
        .onChange(of: text) { _, new in parsed = QuickAdd.parse(new, today: store.today) }
    }

    /// Read at the moment of the tap: what is drawn can be a few letters behind fast typing.
    private var typed: QuickAdd { QuickAdd.parse(text, today: store.today) }

    private func hints(_ q: QuickAdd) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) {
                if let d = q.day { hint("calendar", Names.relative(d, today: store.today)) }
                if let t = q.time { hint("clock.fill", Clock.text(t)) }
                if let r = q.rule { hint("repeat", r.text) }
                if let l = q.length { hint("hourglass", Fmt.duration(minutes: l)) }
                if q.goal > 1 { hint("number", "×\(q.goal)") }
                if q.priority != .none { hint("exclamationmark.circle.fill", q.priority.title) }
                ForEach(q.tags, id: \.self) { hint("tag.fill", $0) }
            }
        }
    }

    private func hint(_ icon: String, _ text: String) -> some View {
        Label(text, systemImage: icon).labelStyle(TightLabel()).font(.caption.weight(.semibold)).padding(.horizontal, 10).padding(.vertical, 6)
            .foregroundStyle(.white).background(Color.accent.gradient, in: Capsule()).transition(Motion.pop)
    }

    private func make(_ q: QuickAdd) -> TaskItem {
        var t = store.quickTask(q, day: day, list: list)
        if t.icon == "sf:checkmark", let guess = IconCatalog.guess(t.title) { t.icon = guess }
        return t
    }

    private func add(_ q: QuickAdd) {
        guard !q.title.isEmpty else { return }
        let t = make(q)
        Motion.run { store.saveTask(t, replacing: nil) }
        Haptic.success()
        text = ""
        focused = true
        if t.from != day { Snack.shared.show(L("Добавлено: \(Names.relative(t.from, today: store.today).lowercased())", "Added: \(Names.relative(t.from, today: store.today).lowercased())"), icon: "calendar.badge.checkmark") }
        if t.time != nil && Notifier.shared.allowed == nil { Notifier.shared.ask() }
    }

    private func openEditor(_ q: QuickAdd) {
        focused = false
        Router.shared.sheet = .newTask(text.isEmpty ? store.blankTask(day, list: list) : make(q))
        text = ""
    }
}

private struct SelectionBar: View {
    @Binding var picked: Set<String>
    @Binding var selecting: Bool
    var day: Day
    @Environment(Store.self) private var store

    var body: some View {
        let list = store.tasks(on: day).filter { picked.contains($0.id) }
        VStack(spacing: 11) {
            Text(list.isEmpty ? L("Выбери задачи", "Pick tasks") : L("Выбрано: \(list.count)", "Selected: \(list.count)")).font(.subheadline.weight(.semibold)).contentTransition(.numericText())
            HStack(spacing: 6) {
                button(L("Готово", "Done"), "checkmark.circle.fill", .good, list) { for t in list where !store.book.isDone(t, day) { store.toggleTask(t, day) } }
                button(L("Завтра", "Tomorrow"), "arrow.right.circle.fill", .warn, list) { store.moveTasks(list.filter { !store.book.isDone($0, day) }, from: day, to: store.today + 1) }
                Menu {
                    ForEach(TaskPriority.allCases.reversed(), id: \.self) { p in Button(p.title) { store.setPriority(list, p); finish() } }
                } label: { face(L("Важность", "Priority"), "exclamationmark.circle.fill", .accent) }.disabled(list.isEmpty)
                Menu {
                    Button(L("Без списка", "No list")) { store.setList(list, nil); finish() }
                    ForEach(store.book.lists) { l in Button(l.name) { store.setList(list, l.id); finish() } }
                } label: { face(L("Список", "List"), "folder.fill", .accent) }.disabled(list.isEmpty)
                button(L("Удалить", "Delete"), "trash.fill", .bad, list) { store.deleteTasks(list) }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .padding(.horizontal, 12)
        .padding(.bottom, TabBar.height + 8)
        .transition(Motion.up)
    }

    private func finish() { Motion.run { selecting = false; picked = [] } }

    private func button(_ text: String, _ icon: String, _ color: Color, _ list: [TaskItem], _ action: @escaping () -> Void) -> some View {
        Button { Motion.run { action() }; finish() } label: { face(text, icon, color) }.buttonStyle(.press).disabled(list.isEmpty)
    }

    private func face(_ text: String, _ icon: String, _ color: Color) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon).font(.title3).foregroundStyle(color)
            Text(text).font(.caption2).foregroundStyle(.primary).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }
}

/// Mood, journal, meditation and focus under the tasks of a day.
private struct DayExtras: View {
    var day: Day
    @Environment(Store.self) private var store

    var body: some View {
        VStack(spacing: 10) {
            MoodCard(day: day)
            HStack(spacing: 10) {
                tile(L("Дневник", "Journal"), "book.closed.fill", "#AC8E68", journalNote) { Router.shared.sheet = .journal(day) }
                tile(L("Медитация", "Meditation"), "leaf.fill", "#66D4CF", mindNote) { Router.shared.sheet = .meditation }
                tile(L("Фокус", "Focus"), "scope", "#5E5CE6", focusNote) { Router.shared.sheet = .focus(nil) }
            }
        }
        .padding(.top, 14)
    }

    private var journalNote: String {
        let text = store.book.note(day)
        return text.isEmpty ? L("пусто", "empty") : countText(text.split(whereSeparator: \.isWhitespace).count, "слово", "слова", "слов", "word", "words")
    }

    private var mindNote: String {
        let s = (store.book.sessions[day] ?? []).reduce(0, +)
        return s == 0 ? L("не было", "none") : Fmt.duration(minutes: max(1, s / 60))
    }

    private var focusNote: String {
        let s = store.tasks(on: day).reduce(0) { $0 + store.book.state($1.id, day).focus }
        return s == 0 ? L("не было", "none") : Fmt.duration(minutes: max(1, s / 60))
    }

    private func tile(_ title: String, _ icon: String, _ color: String, _ note: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                IconBadge(icon: "sf:" + icon, color: color, size: 34)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75)
                    Text(note).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Color.card, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(Color.line, lineWidth: 1))
        }
        .buttonStyle(.press)
    }
}

struct MoodCard: View {
    var day: Day
    @Environment(Store.self) private var store

    static let faces = ["😞", "🙁", "😐", "🙂", "😄"]

    var body: some View {
        let mood = store.book.moods[day] ?? DayMood()
        Card(padding: 13) {
            HStack {
                Text(L("Настроение", "Mood")).font(.subheadline.weight(.semibold))
                Spacer(minLength: 8)
                HStack(spacing: 4) {
                    ForEach(1...5, id: \.self) { n in
                        Button {
                            Haptic.select()
                            var m = mood
                            m.mood = m.mood == n ? 0 : n
                            Motion.run(Motion.bouncy) { store.setMood(day, m) }
                        } label: {
                            Text(MoodCard.faces[n - 1]).font(.system(size: mood.mood == n ? 30 : 23)).saturation(mood.mood == 0 || mood.mood == n ? 1 : 0.15).opacity(mood.mood == 0 || mood.mood == n ? 1 : 0.55)
                                .frame(width: 38, height: 38)
                        }
                        .buttonStyle(.press)
                        .accessibilityLabel(L("Настроение \(n) из 5", "Mood \(n) of 5"))
                    }
                }
            }
        }
    }
}
