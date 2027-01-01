import SwiftUI

/// Creates a task or changes an existing one. Changes of a repeating task apply from today on.
struct TaskEditor: View {
    @State private var task: TaskItem
    @State private var start: Day
    var old: TaskItem?
    var day: Day
    /// Called with the saved task, for templates and onboarding.
    var done: ((TaskItem) -> Void)?

    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var removing: TaskItem?
    @State private var newList: TaskList?
    @State private var more = false
    @FocusState private var titleFocused: Bool

    init(task: TaskItem, old: TaskItem?, day: Day, done: ((TaskItem) -> Void)? = nil) {
        _task = State(initialValue: task)
        _start = State(initialValue: task.from)
        self.old = old
        self.day = day
        self.done = done
    }

    var body: some View {
        NavigationStack {
            Form {
                TitleSection(task: $task, start: $start, focused: $titleFocused)
                WhenSection(task: $task, start: $start)
                RepeatSection(task: $task, start: start)
                AlertSection(task: $task)
                StepsSection(task: $task)
                PlaceSection(task: $task, newList: $newList)
                Section(L("Заметка", "Note")) {
                    TextField(L("Подробности, ссылка, адрес…", "Details, a link, an address…"), text: $task.note, axis: .vertical).lineLimit(2...10)
                }
                .rowBackground()
                extra
                if old != nil { bottom }
            }
            .page(old == nil ? L("Новая задача", "New task") : L("Задача", "Task"), tint: Color(hex: task.color), inline: true)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Отмена", "Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(old == nil ? L("Добавить", "Add") : L("Сохранить", "Save")) { save() }.fontWeight(.semibold).disabled(!valid)
                }
            }
            .keyboardDone()
            .animation(Motion.spring, value: task.rule)
            .animation(Motion.spring, value: task.time == nil)
            .animation(Motion.spring, value: more)
        }
        .sheetStyle()
        .sheet(item: $newList) { l in ListEditor(list: l) { saved in task.list = saved.id } }
        .taskDeletion($removing, day: day) { dismiss() }
        .onAppear { if old == nil && task.title.isEmpty { titleFocused = true } }
    }

    private var valid: Bool {
        !task.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !(task.rule.kind == .week && task.rule.mask == 0)
    }

    private var extra: some View {
        Section {
            DisclosureGroup(L("Ещё", "More"), isExpanded: $more) {
                Stepper(value: $task.goal, in: 1...500) {
                    LabeledContent(L("Раз в день", "Times a day")) { Rolling(text: "\(task.goal)", value: Double(task.goal)).foregroundStyle(task.goal > 1 ? Color.accent : .secondary) }
                }
                if task.goal > 1 { TextField(L("Чего: стаканов, страниц…", "Unit: glasses, pages…"), text: $task.unit) }
                Picker(L("Как отмечать", "How to tick"), selection: $task.kind) {
                    Text(L("Вручную", "By hand")).tag(TaskKind.manual)
                    Text(L("После записи в дневник", "After a journal entry")).tag(TaskKind.journal)
                    Text(L("После медитации", "After meditation")).tag(TaskKind.meditation)
                }
                if !task.repeats && task.kind == .manual {
                    Toggle(L("Переносить, пока не сделано", "Carry over until done"), isOn: $task.carry)
                }
                if old == nil { Button(L("Сохранить как шаблон", "Save as template"), systemImage: "doc.badge.plus") { store.saveTemplate(task) }.disabled(!valid) }
            }
        } footer: {
            if more && !Prefs.shared.carryOver && !task.repeats { Text(L("Перенос выключен в настройках задач.", "Carrying over is off in the task settings.")) }
        }
        .rowBackground()
    }

    @ViewBuilder
    private var bottom: some View {
        Section {
            if let old, old.repeats {
                Button(L("Завершить с сегодняшнего дня", "End from today"), systemImage: "archivebox") { Motion.run { store.endTask(old, from: store.today) }; dismiss() }
            }
            Button(L("Удалить", "Delete"), systemImage: "trash", role: .destructive) {
                guard let old else { return }
                if old.repeats { removing = old } else { Motion.run { store.deleteTask(old) }; dismiss() }
            }
            .foregroundStyle(Color.bad)
        } footer: {
            if old?.repeats == true { Text(L("Изменения действуют с сегодняшнего дня. Прошлые отметки и статистика не меняются.", "Changes apply from today. Earlier marks and statistics stay as they are.")) }
        }
        .rowBackground()
    }

    private func save() {
        guard valid else { return }
        var t = task
        t.title = t.title.trimmingCharacters(in: .whitespacesAndNewlines)
        t.subtasks.removeAll { $0.title.trimmingCharacters(in: .whitespaces).isEmpty }
        if t.time == nil { t.nag = 0 }
        if t.goal <= 1 { t.unit = "" }
        if t.repeats {
            if let until = t.until, until < start || until == start && old?.repeats != true { t.until = nil }
            let startMoved = start != task.from
            if startMoved || old?.repeats != true || old?.rule != t.rule { t.anchor = start }
            t.from = start
            // The past of a habit stays as it was.
            if old != nil && !startMoved { t.from = max(task.from, store.today) }
        } else {
            t.from = start
            t.anchor = start
            if start != old?.from { t.carried = 0 }
        }
        Motion.run { store.saveTask(t, replacing: old) }
        if t.time != nil && Notifier.shared.allowed == nil { Notifier.shared.ask() }
        Haptic.success()
        done?(t)
        dismiss()
    }
}

// MARK: Title

private struct TitleSection: View {
    @Binding var task: TaskItem
    @Binding var start: Day
    var focused: FocusState<Bool>.Binding
    @Environment(Store.self) private var store

    var body: some View {
        let found = QuickAdd.parse(task.title, today: store.today)
        Section {
            HStack(spacing: 14) {
                IconButton(icon: $task.icon, color: $task.color)
                TextField(L("Что нужно сделать?", "What needs to be done?"), text: $task.title, axis: .vertical)
                    .font(.title3.weight(.semibold))
                    .lineLimit(1...4)
                    .focused(focused)
                    .submitLabel(.done)
                    .onChange(of: task.title) { _, new in
                        // Return closes the keyboard instead of breaking the line.
                        if new.contains("\n") { task.title = new.replacingOccurrences(of: "\n", with: ""); focused.wrappedValue = false }
                    }
            }
            if !found.isPlain && !found.title.isEmpty {
                Button { apply(found) } label: {
                    Label(L("Распознано: ", "Found: ") + found.summary(store.today), systemImage: "wand.and.stars").font(.subheadline)
                }
                .transition(Motion.pop)
            }
            if task.icon == "sf:checkmark", let icon = IconCatalog.guess(task.title) {
                Button { Haptic.select(); Motion.run(Motion.bouncy) { task.icon = icon } } label: {
                    HStack(spacing: 9) {
                        IconView(icon: icon, size: 16, color: Color(hex: task.color))
                        Text(L("Поставить этот значок", "Use this icon")).font(.subheadline)
                    }
                }
                .transition(Motion.pop)
            }
        }
        .rowBackground()
        .animation(Motion.snappy, value: found)
    }

    private func apply(_ q: QuickAdd) {
        Haptic.success()
        Motion.run {
            task.title = q.title
            if let d = q.day { start = d }
            if let t = q.time { task.time = t }
            if let r = q.rule { task.rule = r }
            if let l = q.length { task.length = l }
            if q.goal > 1 { task.goal = q.goal }
            if q.priority != .none { task.priority = q.priority }
            for tag in q.tags {
                if let l = store.book.lists.first(where: { $0.name.lowercased() == tag.lowercased() }) { task.list = l.id } else if !task.tags.contains(tag) { task.tags.append(tag) }
            }
        }
    }
}

extension QuickAdd {
    /// Everything recognised in one line.
    func summary(_ today: Day) -> String {
        var parts: [String] = []
        if let day { parts.append(Names.relative(day, today: today).lowercased()) }
        if let time { parts.append(Clock.text(time)) }
        if let rule { parts.append(rule.text) }
        if let length { parts.append(Fmt.duration(minutes: length)) }
        if goal > 1 { parts.append("×\(goal)") }
        if priority != .none { parts.append(priority.title.lowercased()) }
        parts += tags.map { "#" + $0 }
        return parts.joined(separator: ", ")
    }
}

// MARK: Date and time

private struct WhenSection: View {
    @Binding var task: TaskItem
    @Binding var start: Day
    @Environment(Store.self) private var store

    private static let lengths = [15, 30, 45, 60, 90, 120]

    var body: some View {
        let today = store.today
        Section {
            if !task.repeats {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        quick(L("Сегодня", "Today"), today)
                        quick(L("Завтра", "Tomorrow"), today + 1)
                        quick(L("Суббота", "Saturday"), today + ((5 - today.weekday + 6) % 7 + 1))
                        quick(L("Понедельник", "Monday"), today.weekStart + 7)
                        quick(L("Через месяц", "In a month"), today.addingMonths(1))
                    }
                    .padding(.vertical, 2)
                }
            }
            DatePicker(task.repeats ? L("Начиная с", "Starting") : L("День", "Day"), selection: $start.date, displayedComponents: .date)
            Toggle(isOn: Binding(get: { task.time != nil }, set: { on in Motion.run { task.time = on ? nextHour : nil } })) {
                Label(L("Время", "Time"), systemImage: "clock")
            }
            if task.time != nil {
                TimeField(title: L("Начало", "Start"), minutes: Binding(get: { task.time ?? 540 }, set: { task.time = $0 }))
            }
            Picker(selection: Binding(get: { task.length ?? 0 }, set: { task.length = $0 == 0 ? nil : $0 })) {
                Text(L("Не указана", "Not set")).tag(0)
                ForEach(choices, id: \.self) { Text(Fmt.duration(minutes: $0)).tag($0) }
            } label: { Label(L("Длительность", "Length"), systemImage: "hourglass") }
        } header: {
            Text(L("Когда", "When"))
        }
        .rowBackground()
    }

    /// A length typed as text, such as 25 minutes, stays among the choices.
    private var choices: [Int] {
        Array(Set(WhenSection.lengths + [5, 10, 20, 25, 180, 240] + (task.length.map { [$0] } ?? []))).sorted()
    }

    private var nextHour: Int { min(23 * 60, (Clock.minutes(of: Date()) / 60 + 1) * 60) }

    private func quick(_ title: String, _ d: Day) -> some View { Chip(text: title, on: start == d) { Motion.run { start = d } } }
}

// MARK: Repeat

private struct RepeatSection: View {
    @Binding var task: TaskItem
    var start: Day

    var body: some View {
        Section {
            Picker(selection: Binding(get: { task.rule.kind }, set: { change($0) })) {
                Text(L("Не повторять", "Never")).tag(RepeatRule.Kind.once)
                Text(L("По дням недели", "On weekdays")).tag(RepeatRule.Kind.week)
                Text(L("Раз в несколько дней", "Every few days")).tag(RepeatRule.Kind.days)
                Text(L("Сколько-то раз в неделю", "Times a week")).tag(RepeatRule.Kind.quota)
                Text(L("Каждый месяц", "Monthly")).tag(RepeatRule.Kind.month)
                Text(L("Каждый год", "Yearly")).tag(RepeatRule.Kind.year)
            } label: { Label(L("Повтор", "Repeat"), systemImage: "repeat") }
            switch task.rule.kind {
            case .once: EmptyView()
            case .week:
                HStack(spacing: 8) {
                    preset(L("Каждый день", "Every day"), 127)
                    preset(L("Будни", "Weekdays"), 31)
                    preset(L("Выходные", "Weekend"), 96)
                }
                WeekdayPicker(mask: $task.rule.mask)
                Stepper(value: $task.rule.n, in: 1...12) {
                    Text(task.rule.n == 1 ? L("Каждую неделю", "Every week") : L("Раз в \(task.rule.n) \(plural(task.rule.n, "неделю", "недели", "недель"))", "Every \(task.rule.n) weeks"))
                }
            case .days:
                Stepper(value: $task.rule.n, in: 1...180) { Text(task.rule.text.prefix(1).uppercased() + task.rule.text.dropFirst()) }
            case .quota:
                Stepper(value: $task.rule.n, in: 1...7) { Text(task.rule.text) }
            case .month:
                Stepper(value: $task.rule.n, in: 1...24) { Text(L("\(task.rule.text), \(start.dayOfMonth)-го числа", "\(task.rule.text), day \(start.dayOfMonth)")) }
            case .year:
                Text(L("Каждый год, \(Names.dayMonth(start, today: start))", "Every year, \(Names.dayMonth(start, today: start))"))
            }
            if task.repeats {
                Toggle(L("Закончить в определённый день", "End on a date"), isOn: Binding(get: { task.until != nil }, set: { on in Motion.run { task.until = on ? max(start, Day.today) + 30 : nil } }))
                if let until = task.until {
                    DatePicker(L("Последний день", "Last day"), selection: Binding(get: { until.at(minutes: 720) }, set: { task.until = Day($0) }), in: start.date..., displayedComponents: .date)
                }
            }
        } footer: {
            if task.repeats && task.rule.kind != .quota { Text(upcoming) }
            if task.rule.kind == .quota { Text(L("Задача видна каждый день, пока не выполнишь её нужное число раз за неделю.", "The task shows every day until it is done enough times that week.")) }
        }
        .rowBackground()
    }

    private func preset(_ title: String, _ mask: Int) -> some View {
        Chip(text: title, on: task.rule.mask == mask) { Motion.run { task.rule.mask = mask } }
    }

    private func change(_ kind: RepeatRule.Kind) {
        Motion.run {
            switch kind {
            case .once: task.rule = .once
            case .week: task.rule = .daily
            case .days: task.rule = RepeatRule(.days, n: 2)
            case .quota: task.rule = RepeatRule(.quota, n: 3)
            case .month: task.rule = RepeatRule(.month)
            case .year: task.rule = RepeatRule(.year)
            }
            if kind == .once { task.until = nil } else if task.until == task.from { task.until = nil }
        }
    }

    private var upcoming: String {
        var out: [Day] = [], d = max(start, Day.today), looked = 0
        while out.count < 5 && looked < 800 {
            if task.rule.falls(on: d, anchor: start) && (task.until.map { d <= $0 } ?? true) { out.append(d) }
            d = d + 1
            looked += 1
        }
        guard !out.isEmpty else { return L("По такому правилу дней нет.", "No days match this rule.") }
        return L("Ближайшие: ", "Next: ") + out.map { "\(Names.weekdaysShort[$0.weekday].lowercased()) \(Names.short($0))" }.joined(separator: ", ")
    }
}

struct WeekdayPicker: View {
    @Binding var mask: Int
    var color: Color = .accent

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<7, id: \.self) { i in
                let on = mask >> i & 1 == 1
                Button {
                    Haptic.select()
                    Motion.run(Motion.bouncy) { mask ^= 1 << i }
                } label: {
                    Text(Names.weekdaysShort[i]).font(.footnote.weight(.semibold)).foregroundStyle(on ? Color.white : .secondary)
                        .frame(maxWidth: .infinity).frame(height: 38)
                        .background(on ? AnyShapeStyle(color.gradient) : AnyShapeStyle(Color.raised), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                }
                .buttonStyle(.press)
                .accessibilityLabel(Names.weekdays[i])
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

// MARK: Reminders

private struct AlertSection: View {
    @Binding var task: TaskItem
    @State private var custom = false
    @State private var amount = 20.0

    private static let presets = [0, 5, 10, 15, 30, 60, 120, 1440]

    var body: some View {
        Section {
            if task.time == nil {
                Label(untimed, systemImage: "bell.slash").font(.subheadline).foregroundStyle(.secondary)
            } else {
                Flow(spacing: 7) {
                    ForEach(choices, id: \.self) { m in
                        Chip(text: AlertText.title(m), icon: m == 0 ? "sf:bell.fill" : nil, on: task.alerts.contains(m)) { toggle(m) }
                    }
                    Chip(text: L("Своё", "Custom"), icon: "sf:plus") { custom = true }
                }
                .padding(.vertical, 3)
                Picker(selection: $task.nag) {
                    Text(L("Нет", "No")).tag(0)
                    ForEach([5, 10, 15, 30, 60], id: \.self) { Text(L("Каждые \($0) мин", "Every \($0) min")).tag($0) }
                } label: { Label(L("Повторять, пока не сделано", "Repeat until done"), systemImage: "bell.and.waves.left.and.right") }
            }
        } header: {
            Text(L("Напоминания", "Reminders"))
        } footer: {
            if Notifier.shared.allowed == false { Text(L("Уведомления выключены в настройках iPhone.", "Notifications are off in iPhone settings.")).foregroundStyle(Color.warn) }
        }
        .rowBackground()
        .alert(L("Напомнить заранее", "Remind before"), isPresented: $custom) {
            TextField(L("Минут", "Minutes"), value: $amount, format: .number).keyboardType(.numberPad)
            Button(L("Минут", "Minutes")) { add(1) }
            Button(L("Часов", "Hours")) { add(60) }
            Button(L("Дней", "Days")) { add(1440) }
            Button(L("Отмена", "Cancel"), role: .cancel) {}
        } message: {
            Text(L("Введи число и выбери единицу.", "Type a number and pick a unit."))
        }
    }

    private var untimed: String {
        if let m = Prefs.shared.reminders.untimed { return L("О делах без времени напомню в \(Clock.text(m)).", "Tasks without a time remind at \(Clock.text(m)).") }
        return L("Укажи время, и я напомню.", "Set a time to get a reminder.")
    }

    private var choices: [Int] { Array(Set(AlertSection.presets + task.alerts)).sorted() }

    /// The number is cut first: `Int` stops the app on very large ones.
    private func add(_ unit: Double) { toggle(Int(min(100_000, max(0, amount)) * unit), on: true) }

    private func toggle(_ m: Int, on: Bool? = nil) {
        guard (0...60 * 24 * 60).contains(m) else { return }
        Motion.run(Motion.snappy) {
            if task.alerts.contains(m) { if on != true { task.alerts.removeAll { $0 == m } } } else { task.alerts = (task.alerts + [m]).sorted() }
        }
    }
}

/// "За 15 мин" for a reminder set before the start.
enum AlertText {
    static func title(_ m: Int) -> String {
        if m == 0 { return L("В момент начала", "At the time") }
        if m % 1440 == 0 {
            let d = m / 1440
            return L("За \(d) \(plural(d, "день", "дня", "дней"))", d == 1 ? "1 day before" : "\(d) days before")
        }
        return L("За \(Fmt.duration(minutes: m))", "\(Fmt.duration(minutes: m)) before")
    }
}

// MARK: Steps

private struct StepsSection: View {
    @Binding var task: TaskItem
    @State private var text = ""
    @FocusState private var adding: Bool

    var body: some View {
        Section {
            ForEach($task.subtasks) { $step in
                HStack {
                    Image(systemName: "circle").font(.footnote).foregroundStyle(.secondary)
                    TextField(L("Пункт", "Step"), text: $step.title)
                    Image(systemName: "line.3.horizontal").font(.footnote).foregroundStyle(.tertiary).accessibilityHidden(true)
                }
            }
            .onDelete { task.subtasks.remove(atOffsets: $0) }
            .onMove { task.subtasks.move(fromOffsets: $0, toOffset: $1) }
            HStack {
                Image(systemName: "plus.circle.fill").foregroundStyle(.accent)
                TextField(L("Добавить пункт", "Add a step"), text: $text).focused($adding).submitLabel(.next).onSubmit(add)
                if !text.isEmpty { Button(L("Добавить", "Add"), action: add).font(.subheadline.weight(.semibold)).buttonStyle(.borderless) }
            }
        } header: {
            HStack {
                Text(L("Пункты", "Steps"))
                Spacer()
                if !task.subtasks.isEmpty { Text("\(task.subtasks.count)") }
            }
        }
        .rowBackground()
    }

    private func add() {
        // A pasted list becomes several steps.
        let parts = text.components(separatedBy: CharacterSet(charactersIn: "\n;")).map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " \t-–•*")) }.filter { !$0.isEmpty }
        guard !parts.isEmpty else { return }
        Motion.run { task.subtasks += parts.map { Subtask(title: $0) } }
        Haptic.tap()
        text = ""
        adding = true
    }
}

// MARK: List, priority, tags

private struct PlaceSection: View {
    @Binding var task: TaskItem
    @Binding var newList: TaskList?
    @Environment(Store.self) private var store
    @State private var tag = ""

    var body: some View {
        Section(L("Важность и список", "Priority and list")) {
            HStack(spacing: 7) {
                ForEach(TaskPriority.allCases, id: \.self) { p in
                    let color: Color = p == .high ? .bad : p == .medium ? .warn : p == .low ? .accent : .gray
                    Chip(text: p.title, on: task.priority == p, color: color) { Motion.run { task.priority = p } }
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    Chip(text: L("Без списка", "No list"), icon: "sf:tray", on: task.list == nil) { task.list = nil }
                    ForEach(store.book.lists) { l in Chip(text: l.name, icon: l.icon, on: task.list == l.id, color: Color(hex: l.color)) { task.list = l.id } }
                    Chip(text: L("Новый", "New"), icon: "sf:plus") { newList = TaskList(name: "", icon: "sf:folder.fill", color: TaskPalette.colors[store.book.lists.count % TaskPalette.colors.count], order: Double(store.book.lists.count)) }
                }
                .padding(.vertical, 2)
            }
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    Image(systemName: "tag").foregroundStyle(.secondary)
                    TextField(L("Добавить метку", "Add a tag"), text: $tag).autocorrectionDisabled().textInputAutocapitalization(.never).onSubmit { add(tag) }
                    if !tag.isEmpty { Button(L("Добавить", "Add")) { add(tag) }.font(.subheadline.weight(.semibold)).buttonStyle(.borderless) }
                }
                let known = task.tags + store.book.allTags.filter { !task.tags.contains($0) }.prefix(10)
                if !known.isEmpty {
                    Flow(spacing: 7) {
                        ForEach(known, id: \.self) { t in
                            Chip(text: "#" + t, on: task.tags.contains(t)) { Motion.run { if task.tags.contains(t) { task.tags.removeAll { $0 == t } } else { task.tags.append(t) } } }
                        }
                    }
                }
            }
        }
        .rowBackground()
    }

    private func add(_ text: String) {
        let t = text.trimmingCharacters(in: CharacterSet(charactersIn: " #,")).replacingOccurrences(of: " ", with: "_")
        if !t.isEmpty && !task.tags.contains(t) { Motion.run { task.tags.append(t) } }
        tag = ""
    }
}

/// Name, icon and colour of a list.
struct ListEditor: View {
    @State var list: TaskList
    var done: (TaskList) -> Void = { _ in }
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool

    private static let ideas: [(String, String, String, String)] = [
        ("Дом", "Home", "sf:house.fill", "#30D158"), ("Работа", "Work", "sf:briefcase.fill", "#0A84FF"), ("Учёба", "Study", "sf:graduationcap.fill", "#BF5AF2"),
        ("Покупки", "Shopping", "sf:cart.fill", "#FF9F0A"), ("Здоровье", "Health", "sf:heart.fill", "#FF375F"), ("Привычки", "Habits", "sf:flame.fill", "#FF7A45"),
        ("Финансы", "Money", "sf:creditcard.fill", "#66D4CF"), ("Идеи", "Ideas", "sf:lightbulb.fill", "#FFD60A"), ("Семья", "Family", "sf:figure.2.and.child.holdinghands", "#64D2FF"),
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        IconButton(icon: $list.icon, color: $list.color)
                        TextField(L("Название списка", "List name"), text: $list.name).font(.title3.weight(.semibold)).focused($focused).submitLabel(.done).onSubmit(save)
                    }
                    ColorRow(color: $list.color).listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                }
                .rowBackground()
                if store.list(list.id) == nil {
                    Section(L("Идеи", "Ideas")) {
                        Flow(spacing: 7) {
                            ForEach(ListEditor.ideas, id: \.0) { i in
                                Chip(text: L(i.0, i.1), icon: i.2, color: Color(hex: i.3)) { Motion.run { list.name = L(i.0, i.1); list.icon = i.2; list.color = i.3 } }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .rowBackground()
                } else {
                    Button(L("Удалить список", "Delete list"), role: .destructive) { store.deleteList(list); dismiss() }.foregroundStyle(Color.bad).rowBackground()
                }
            }
            .page(store.list(list.id) == nil ? L("Новый список", "New list") : L("Список", "List"), tint: Color(hex: list.color), inline: true)
            .toolbar {
                CloseButton()
                ToolbarItem(placement: .confirmationAction) { Button(L("Готово", "Done"), action: save).fontWeight(.semibold).disabled(list.name.trimmingCharacters(in: .whitespaces).isEmpty) }
            }
            .onAppear { if list.name.isEmpty { focused = true } }
        }
        .sheetStyle([.medium, .large])
    }

    private func save() {
        list.name = Lines.clean(list.name)
        guard !list.name.isEmpty else { return }
        Motion.run { store.saveList(list) }
        done(list)
        dismiss()
    }
}
