import SwiftUI

/// Month grid with own cells; swiping changes the month.
struct MonthView<Cell: View>: View {
    @Binding var month: Day
    var tap: (Day) -> Void
    @ViewBuilder var cell: (Day) -> Cell
    @State private var forward = true

    var body: some View {
        let first = month.monthStart
        let count = first.daysInMonth, lead = first.weekday
        let rows = (lead + count + 6) / 7
        VStack(spacing: 10) {
            HStack {
                Text(Names.monthYear(first)).font(.headline).contentTransition(.numericText())
                Spacer()
                if first != Store.shared.today.monthStart {
                    Button { change(to: Store.shared.today.monthStart) } label: { arrow("arrow.uturn.backward") }.accessibilityLabel(L("Текущий месяц", "This month"))
                }
                Button { change(to: first.addingMonths(-1)) } label: { arrow("chevron.left") }.accessibilityLabel(L("Прошлый месяц", "Previous month"))
                Button { change(to: first.addingMonths(1)) } label: { arrow("chevron.right") }.accessibilityLabel(L("Следующий месяц", "Next month"))
            }
            .buttonStyle(.press)
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { i in
                    Text(Names.weekdaysShort[i]).font(.caption2.weight(.medium)).foregroundStyle(.secondary).frame(maxWidth: .infinity)
                }
            }
            VStack(spacing: 5) {
                ForEach(0..<rows, id: \.self) { row in
                    HStack(spacing: 5) {
                        ForEach(0..<7, id: \.self) { col in
                            let n = row * 7 + col - lead
                            if n >= 0 && n < count {
                                Button { tap(first + n) } label: { cell(first + n) }.buttonStyle(.press)
                            } else {
                                Color.clear.frame(maxWidth: .infinity).frame(height: 1)
                            }
                        }
                    }
                }
            }
            .id(first)
            .transition(Motion.full ? .asymmetric(insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity), removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity)) : .opacity)
        }
        .clipped()
        .contentShape(Rectangle())
        .simultaneousGesture(DragGesture(minimumDistance: 30).onEnded { v in
            guard abs(v.translation.width) > abs(v.translation.height) * 1.6, abs(v.translation.width) > 50 else { return }
            change(to: first.addingMonths(v.translation.width < 0 ? 1 : -1))
        })
    }

    private func arrow(_ icon: String) -> some View {
        Image(systemName: icon).font(.footnote.weight(.bold)).frame(width: 34, height: 34).background(Color.raised, in: Circle())
    }

    private func change(to new: Day) {
        Haptic.select()
        forward = new > month
        Motion.run { month = new.monthStart }
    }
}

/// Calendar with the load of each day and the tasks of the next weeks. Tasks can be dragged onto a day.
struct TaskPlanView: View {
    var open: (Day) -> Void
    @Environment(Store.self) private var store
    @State private var month = Day.today.monthStart
    @State private var picked = Day.today
    @State private var target: Day?
    @State private var span = 14
    @State private var editing: TaskItem?
    @State private var editingDay = Day.today
    @State private var removing: TaskItem?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                Card(padding: 14) {
                    MonthView(month: $month, tap: { d in
                        Haptic.select()
                        if picked == d { open(d) } else { Motion.run { picked = d; span = 14 } }
                    }) { cell($0) }
                }
                Text(L("Нажми на день ещё раз, чтобы открыть его. Задачу можно удержать и перетащить на другой день.", "Tap a day again to open it. Hold a task and drag it to another day."))
                    .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 6)
                agenda
                Button(L("Показать ещё две недели", "Show two more weeks")) { Motion.run { span += 14 } }.buttonStyle(MainButton(filled: false)).padding(.top, 8)
            }
            .padding(.horizontal)
            .padding(.top, 6)
            .padding(.bottom, TabBar.height + 40)
        }
        .sheet(item: $editing) { TaskEditor(task: $0, old: $0, day: editingDay) }
        .taskDeletion($removing, day: editingDay)
    }

    private func cell(_ d: Day) -> some View {
        let p = store.book.progress(d)
        let on = d == picked, today = d == store.today
        return VStack(spacing: 4) {
            Text("\(d.dayOfMonth)").font(.subheadline.weight(today || on ? .bold : .regular)).monospacedDigit().foregroundStyle(on ? Color.white : today ? .accent : .primary)
            HStack(spacing: 2.5) {
                if p.total > 0 && p.done == p.total {
                    Image(systemName: "checkmark").font(.system(size: 7, weight: .heavy)).foregroundStyle(on ? Color.white : .good)
                } else {
                    ForEach(0..<min(3, p.total), id: \.self) { i in
                        Circle().fill(dot(d, on)).opacity(i < p.done ? 0.35 : 1).frame(width: 4, height: 4)
                    }
                }
            }
            .frame(height: 6)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 44)
        .background(on ? AnyShapeStyle(Color.accent.gradient) : target == d ? AnyShapeStyle(Color.accent.opacity(0.35)) : AnyShapeStyle(Color.raised.opacity(p.total > 0 ? 0.8 : 0.3)), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .scaleEffect(target == d ? 1.12 : 1)
        .animation(Motion.snappy, value: target)
        .dropDestination(for: String.self) { items, _ in drop(items, d) } isTargeted: { inside in
            if inside { target = d; Haptic.select() } else if target == d { target = nil }
        }
        .accessibilityLabel("\(Names.dayMonth(d, today: store.today)), \(countText(p.total, "задача", "задачи", "задач", "task", "tasks"))")
    }

    private func dot(_ d: Day, _ on: Bool) -> Color {
        if on { return .white }
        return d < store.today ? .warn : .accent
    }

    private func drop(_ items: [String], _ to: Day) -> Bool {
        target = nil
        guard let p = items.first?.components(separatedBy: "|"), p.count == 2, let from = Day(key: p[1]), let task = store.book.version(p[0], on: from), from != to else { return false }
        Motion.run { store.moveTask(task, from: from, to: to) }
        return true
    }

    @ViewBuilder
    private var agenda: some View {
        let days = (0..<span).map { picked + $0 }
        let busy = days.filter { !store.book.tasks(on: $0).isEmpty }
        if busy.isEmpty {
            EmptyState(icon: "calendar", title: L("Две недели свободны", "Two free weeks"), text: L("С \(Names.dayMonth(picked, today: store.today)) дел нет.", "Nothing from \(Names.dayMonth(picked, today: store.today))."))
        }
        ForEach(busy) { d in
            let list = store.sorted(store.book.tasks(on: d), d)
            let minutes = list.reduce(0) { $0 + ($1.length ?? 0) }
            HStack(spacing: 8) {
                Button { open(d) } label: {
                    HStack(spacing: 6) {
                        Text(Names.relative(d, today: store.today)).font(.headline)
                        Text(Names.weekdaysShort[d.weekday]).font(.subheadline).foregroundStyle(.secondary)
                        Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(.tertiary)
                    }
                }
                .buttonStyle(.plain)
                Spacer()
                if minutes > 0 { Text(Fmt.duration(minutes: minutes)).font(.caption).foregroundStyle(minutes > 600 ? Color.warn : .secondary) }
                Button { Router.shared.sheet = .newTask(store.blankTask(d)) } label: { Image(systemName: "plus.circle.fill").font(.title3).foregroundStyle(.accent) }
                    .accessibilityLabel(L("Добавить задачу", "Add a task"))
            }
            .padding(.top, 10)
            .padding(.horizontal, 4)
            ForEach(list) { t in
                TaskRow(task: t, day: d) { Router.shared.sheet = .task(t.id, d) }
                    .draggable("\(t.id)|\(d.key)") {
                        HStack { IconView(icon: t.icon, size: 14, color: Color(hex: t.color)); Text(t.title).lineLimit(1) }.padding(10).background(Color.raised, in: Capsule())
                    }
                    .contextMenu {
                        TaskMenu(task: t, day: d, edit: { editingDay = d; editing = t }, remove: {
                            editingDay = d
                            if t.repeats { removing = t } else { Motion.run { store.deleteTask(t) } }
                        })
                    }
            }
        }
    }
}

// MARK: Lists

/// What a list screen shows.
enum TaskFilter: Hashable {
    case list(String), tag(String), inbox, overdue, important, habits, upcoming, archive

    func title(_ store: Store) -> String {
        switch self {
        case .list(let id): return store.list(id)?.name ?? L("Список", "List")
        case .tag(let t): return "#" + t
        case .inbox: return L("Без списка", "No list")
        case .overdue: return L("Просроченные", "Overdue")
        case .important: return L("Важные", "Important")
        case .habits: return L("Привычки", "Habits")
        case .upcoming: return L("Предстоящие", "Upcoming")
        case .archive: return L("Архив", "Archive")
        }
    }

    func items(_ store: Store) -> [TaskItem] {
        let book = store.book, today = store.today
        func live(_ t: TaskItem) -> Bool { !book.isEnded(t.id, today: today) }
        switch self {
        case .list(let id): return book.overview().filter { $0.list == id }
        case .tag(let tag): return book.overview().filter { $0.tags.contains(tag) }
        case .inbox: return book.overview().filter { $0.list == nil && live($0) }
        case .overdue: return book.overdue(today: today)
        case .important: return book.overview().filter { $0.priority == .high && live($0) }
        case .habits: return book.overview().filter { $0.repeats && live($0) }
        case .upcoming: return book.overview().filter { !$0.repeats && $0.from > today && live($0) }
        case .archive: return book.overview().filter { !live($0) }
        }
    }
}

struct TaskListsView: View {
    @Environment(Store.self) private var store
    @State private var editing: TaskList?

    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 11)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                LazyVGrid(columns: columns, spacing: 11) {
                    smart(.upcoming, "calendar", "#0A84FF")
                    smart(.habits, "flame.fill", "#FF9F0A")
                    smart(.important, "exclamationmark.circle.fill", "#FF453A")
                    smart(.inbox, "tray.fill", "#8E8E93")
                    if !store.book.overdue(today: store.today).isEmpty { smart(.overdue, "clock.badge.exclamationmark.fill", "#FF7A45") }
                    smart(.archive, "archivebox.fill", "#66D4CF")
                }
                SectionTitle(L("Мои списки", "My lists"), icon: "folder.fill") {
                    Button { newList() } label: { Image(systemName: "plus.circle.fill").font(.title3) }.accessibilityLabel(L("Новый список", "New list"))
                }
                if store.book.lists.isEmpty {
                    Card { EmptyState(icon: "folder.badge.plus", title: L("Списков пока нет", "No lists yet"), text: L("Раздели дела: дом, работа, покупки. В строке ввода можно писать «#дом».", "Split tasks into home, work, shopping. Type “#home” while adding."), button: L("Создать список", "Create a list")) { newList() } }
                } else {
                    LazyVGrid(columns: columns, spacing: 11) { ForEach(store.book.lists) { card($0) } }
                }
                let tags = store.book.allTags
                if !tags.isEmpty {
                    SectionTitle(L("Метки", "Tags"), icon: "tag.fill")
                    Flow {
                        ForEach(tags, id: \.self) { t in
                            NavigationLink { TaskListDetail(filter: .tag(t)) } label: {
                                Text("#" + t).font(.subheadline.weight(.medium)).padding(.horizontal, 13).padding(.vertical, 8).background(Color.raised, in: Capsule())
                            }
                            .buttonStyle(.press)
                        }
                    }
                }
            }
            .padding(.horizontal)
            .padding(.top, 6)
            .padding(.bottom, TabBar.height + 40)
        }
        .sheet(item: $editing) { ListEditor(list: $0) }
    }

    private func newList() {
        let n = store.book.lists.count
        editing = TaskList(name: "", icon: "sf:folder.fill", color: TaskPalette.colors[n % TaskPalette.colors.count], order: Double(n))
    }

    private func smart(_ filter: TaskFilter, _ icon: String, _ color: String) -> some View {
        NavigationLink { TaskListDetail(filter: filter) } label: {
            tile("sf:" + icon, color, filter.title(store), "\(filter.items(store).count)", nil)
        }
        .buttonStyle(.press)
    }

    private func card(_ l: TaskList) -> some View {
        let all = store.book.overview().filter { $0.list == l.id }
        let live = all.filter { !store.book.isEnded($0.id, today: store.today) }
        let day = store.book.tasks(on: store.today).filter { $0.list == l.id }
        let done = day.filter { store.book.isDone($0, store.today) }.count
        return NavigationLink { TaskListDetail(filter: .list(l.id)) } label: {
            tile(l.icon, l.color, l.name, "\(live.count)", day.isEmpty ? nil : Double(done) / Double(day.count))
        }
        .buttonStyle(.press)
        .contextMenu {
            Button(L("Изменить", "Edit"), systemImage: "pencil") { editing = l }
            Button(L("Удалить список", "Delete list"), systemImage: "trash", role: .destructive) { store.deleteList(l) }
        }
    }

    private func tile(_ icon: String, _ color: String, _ title: String, _ value: String, _ progress: Double?) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                IconBadge(icon: icon, color: color, size: 38)
                Spacer()
                if let progress { Ring(value: progress, color: Color(hex: color), width: 4).frame(width: 30, height: 30) }
                Text(value).font(.title2.weight(.bold)).monospacedDigit().contentTransition(.numericText())
            }
            Text(title).font(.subheadline.weight(.semibold)).lineLimit(1)
        }
        .padding(14)
        .background(Color.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.line, lineWidth: 1))
    }
}

struct TaskListDetail: View {
    var filter: TaskFilter
    @Environment(Store.self) private var store
    @State private var editing: TaskItem?
    @State private var removing: TaskItem?
    @State private var list: TaskList?

    var body: some View {
        let today = store.today, book = store.book
        let all = filter.items(store)
        let live = all.filter { !book.isEnded($0.id, today: today) }
        let late = live.filter { !$0.repeats && $0.from < today }
        let now = live.filter { t in book.version(t.id, on: today)?.falls(on: today) ?? false }
        let nowIds = Set(now.map(\.id))
        let later = live.filter { !$0.repeats && $0.from > today }.sorted { ($0.from, $0.time ?? 2000) < ($1.from, $1.time ?? 2000) }
        let habits = live.filter { $0.repeats && !nowIds.contains($0.id) }.sorted { store.nextDay($0) < store.nextDay($1) }
        let ended = all.filter { book.isEnded($0.id, today: today) }.sorted { $0.from > $1.from }
        List {
            Group {
                section(L("Просроченные", "Overdue"), late.sorted { $0.from < $1.from }, dated: true)
                section(L("Сегодня", "Today"), store.sorted(now, today), dated: false)
                section(L("Предстоящие", "Upcoming"), later, dated: true)
                section(L("Повторяются", "Repeating"), habits, dated: true)
                section(L("Завершённые", "Finished"), ended, dated: true)
                if all.isEmpty { EmptyState(icon: "tray", title: L("Здесь пусто", "Nothing here")) }
                Color.clear.frame(height: 120)
            }
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
        }
        .listStyle(.plain)
        .environment(\.defaultMinListRowHeight, 0)
        .overlay(alignment: .bottom) {
            if case .list(let id) = filter { QuickAddBar(day: today, list: id) }
        }
        .page(filter.title(store), tint: tint, inline: true)
        .toolbar {
            if case .list(let id) = filter, let l = store.list(id) {
                ToolbarItem(placement: .topBarTrailing) { Button { list = l } label: { Image(systemName: "pencil.circle") }.accessibilityLabel(L("Изменить список", "Edit list")) }
            }
        }
        .sheet(item: $editing) { TaskEditor(task: $0, old: $0, day: store.nextDay($0)) }
        .sheet(item: $list) { ListEditor(list: $0) }
        .taskDeletion($removing, day: today)
    }

    private var tint: Color? {
        if case .list(let id) = filter { return store.list(id).map { Color(hex: $0.color) } }
        return nil
    }

    @ViewBuilder
    private func section(_ title: String, _ items: [TaskItem], dated: Bool) -> some View {
        if !items.isEmpty {
            HStack { Text(title).font(.subheadline.weight(.semibold)); Text("\(items.count)").font(.caption.weight(.semibold)).foregroundStyle(.secondary); Spacer() }.padding(.top, 10).padding(.leading, 4)
            ForEach(items) { t in
                let day = dated ? (book(t) ? t.from : store.nextDay(t)) : store.today
                TaskRow(task: t, day: day, showDate: dated && !t.repeats) { Router.shared.sheet = .task(t.id, day) }
                    .contextMenu {
                        if store.book.isEnded(t.id, today: store.today) && t.repeats { Button(L("Вернуть", "Bring back"), systemImage: "arrow.uturn.backward") { Motion.run { store.restoreTask(t.id) } } }
                        TaskMenu(task: t, day: day, edit: { editing = t }, remove: { remove(t) })
                    }
                    .swipeActions(edge: .trailing) {
                        Button(L("Удалить", "Delete"), systemImage: "trash") { remove(t) }.tint(.bad)
                        Button(L("Изменить", "Edit"), systemImage: "pencil") { editing = t }.tint(.accent)
                    }
            }
        }
    }

    /// Ended tasks show their own day.
    private func book(_ t: TaskItem) -> Bool { !t.repeats || store.book.isEnded(t.id, today: store.today) }

    private func remove(_ t: TaskItem) { if t.repeats { removing = t } else { Motion.run { store.deleteTask(t) } } }
}

// MARK: Search

struct TaskSearchView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var archive = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 11) {
                SearchField(text: $text, prompt: L("Название, пункт, заметка, метка…", "Title, step, note, tag…"))
                HStack(spacing: 8) {
                    Chip(text: L("Активные", "Active"), on: !archive) { Motion.run { archive = false } }
                    Chip(text: L("С архивом", "With archive"), on: archive) { Motion.run { archive = true } }
                    Spacer()
                }
                results
            }
            .padding(.horizontal)
            .padding(.top, 8)
            .page(L("Поиск", "Search"), inline: true)
            .toolbar { CloseButton() }
        }
        .sheetStyle()
    }

    private var results: some View {
        let found = store.book.search(text).filter { archive || !store.book.isEnded($0.id, today: store.today) }.sorted { $0.from > $1.from }
        let notes = text.count < 2 ? [] : store.book.journalDays.sorted(by: >).filter { store.book.note($0).localizedCaseInsensitiveContains(text) }
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 9) {
                if text.isEmpty {
                    EmptyState(icon: "magnifyingglass", title: L("Поиск по задачам и дневнику", "Search tasks and journal"))
                } else if found.isEmpty && notes.isEmpty {
                    EmptyState(icon: "questionmark.circle", title: L("Ничего не нашлось", "Nothing found"))
                }
                ForEach(found) { t in
                    let day = store.nextDay(t)
                    TaskRow(task: t, day: day, showDate: true) { go { Router.shared.sheet = .task(t.id, day) } }
                }
                if !notes.isEmpty {
                    SectionTitle(L("Дневник", "Journal"), icon: "book.closed.fill").padding(.top, 8)
                    ForEach(notes.prefix(40)) { d in
                        Button { go { Router.shared.sheet = .journal(d) } } label: {
                            Card(padding: 13) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(Names.dayMonth(d, today: store.today)).font(.subheadline.weight(.semibold))
                                    Text(store.book.note(d)).font(.subheadline).foregroundStyle(.secondary).lineLimit(3)
                                }
                            }
                        }
                        .buttonStyle(.press)
                    }
                }
            }
            .padding(.bottom, 30)
        }
    }

    private func go(_ action: @escaping () -> Void) {
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: action)
    }
}
