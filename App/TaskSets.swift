import SwiftUI

/// Ready-made groups of habits and tasks.
struct TaskPack: Identifiable {
    struct Entry: Identifiable {
        var ru: String
        var en: String
        var icon: String
        var color: String
        var rule: RepeatRule = .daily
        var time: Int?
        var length: Int?
        var goal = 1
        var unitRu = ""
        var unitEn = ""
        var kind: TaskKind = .manual
        var steps: [(String, String)] = []
        var id: String { ru }
        var title: String { L(ru, en) }

        func task(on day: Day) -> TaskItem {
            var t = TaskItem(title: title, on: day, rule: rule)
            t.icon = icon
            t.color = color
            t.time = time
            t.length = length
            t.goal = goal
            t.unit = L(unitRu, unitEn)
            t.kind = kind
            t.subtasks = steps.map { Subtask(title: L($0.0, $0.1)) }
            t.alerts = [Prefs.shared.defaultAlert]
            return t
        }
    }

    var id: String
    var ru: String
    var en: String
    var icon: String
    var color: String
    var entries: [Entry]
    var title: String { L(ru, en) }

    static let all: [TaskPack] = [morning, evening, health, mind, home, work, money, people]

    private static func at(_ hour: Int, _ minute: Int = 0) -> Int { hour * 60 + minute }

    private static let morning = TaskPack(id: "morning", ru: "Утро", en: "Morning", icon: "sf:sunrise.fill", color: "#FF9F0A", entries: [
        Entry(ru: "Стакан воды", en: "Glass of water", icon: "sf:drop.fill", color: "#64D2FF", time: at(7, 15)),
        Entry(ru: "Зарядка", en: "Morning exercise", icon: "sf:figure.flexibility", color: "#FF9F0A", time: at(7, 30), length: 10),
        Entry(ru: "Умыться и почистить зубы", en: "Wash and brush teeth", icon: "🪥", color: "#66D4CF", time: at(7, 45)),
        Entry(ru: "Заправить кровать", en: "Make the bed", icon: "sf:bed.double.fill", color: "#5E5CE6"),
        Entry(ru: "Завтрак", en: "Breakfast", icon: "🍳", color: "#FFD60A", time: at(8)),
        Entry(ru: "План на день", en: "Plan the day", icon: "sf:checklist", color: "#0A84FF", time: at(8, 20), length: 5),
    ])

    private static let evening = TaskPack(id: "evening", ru: "Вечер", en: "Evening", icon: "sf:moon.stars.fill", color: "#5E5CE6", entries: [
        Entry(ru: "Убрать телефон за час до сна", en: "Phone away an hour before bed", icon: "sf:iphone", color: "#8E8E93", time: at(22)),
        Entry(ru: "Собрать вещи на завтра", en: "Pack for tomorrow", icon: "sf:backpack.fill", color: "#FF9F0A", time: at(21)),
        Entry(ru: "Записать день в дневник", en: "Write in the journal", icon: "sf:book.closed.fill", color: "#AC8E68", time: at(21, 30), kind: .journal),
        Entry(ru: "Почитать", en: "Read", icon: "sf:book.fill", color: "#BF5AF2", time: at(22, 10), length: 20),
        Entry(ru: "Лечь вовремя", en: "Go to bed on time", icon: "sf:moon.zzz.fill", color: "#5E5CE6", time: at(23)),
    ])

    private static let health = TaskPack(id: "health", ru: "Здоровье", en: "Health", icon: "sf:heart.fill", color: "#FF375F", entries: [
        Entry(ru: "Пить воду", en: "Drink water", icon: "sf:waterbottle.fill", color: "#64D2FF", goal: 8, unitRu: "стаканов", unitEn: "glasses"),
        Entry(ru: "10 000 шагов", en: "10,000 steps", icon: "sf:figure.walk", color: "#30D158"),
        Entry(ru: "Медитация", en: "Meditation", icon: "sf:leaf.fill", color: "#66D4CF", kind: .meditation),
        Entry(ru: "Без сладкого", en: "No sweets", icon: "🍬", color: "#FF6482"),
        Entry(ru: "Овощи и фрукты", en: "Vegetables and fruit", icon: "🥗", color: "#4CD964", goal: 5, unitRu: "порций", unitEn: "servings"),
        Entry(ru: "Растяжка", en: "Stretching", icon: "sf:figure.cooldown", color: "#FF7A45", rule: RepeatRule(.quota, n: 3), length: 15),
    ])

    private static let mind = TaskPack(id: "mind", ru: "Развитие", en: "Growth", icon: "sf:brain.head.profile", color: "#BF5AF2", entries: [
        Entry(ru: "Иностранный язык", en: "Foreign language", icon: "sf:character.book.closed.fill", color: "#0A84FF", length: 20),
        Entry(ru: "20 страниц книги", en: "20 pages of a book", icon: "sf:books.vertical.fill", color: "#BF5AF2", goal: 20, unitRu: "страниц", unitEn: "pages"),
        Entry(ru: "Учить новое", en: "Learn something new", icon: "sf:graduationcap.fill", color: "#5E5CE6", rule: RepeatRule(.week, mask: 31), length: 30),
        Entry(ru: "Без соцсетей до обеда", en: "No social media before noon", icon: "sf:hand.raised.fill", color: "#FF453A"),
        Entry(ru: "Три благодарности", en: "Three things to be grateful for", icon: "🙏", color: "#FFD60A", goal: 3),
    ])

    private static let home = TaskPack(id: "home", ru: "Дом", en: "Home", icon: "sf:house.fill", color: "#30D158", entries: [
        Entry(ru: "Помыть посуду", en: "Do the dishes", icon: "sf:dishwasher.fill", color: "#64D2FF"),
        Entry(ru: "Вынести мусор", en: "Take out the trash", icon: "sf:trash.fill", color: "#8E8E93", rule: RepeatRule(.days, n: 2)),
        Entry(ru: "Уборка", en: "Clean the house", icon: "🧹", color: "#30D158", rule: RepeatRule(.week, mask: 32), length: 60,
              steps: [("Пыль", "Dust"), ("Пылесос", "Vacuum"), ("Полы", "Floors"), ("Ванная", "Bathroom")]),
        Entry(ru: "Стирка", en: "Laundry", icon: "sf:washer.fill", color: "#0A84FF", rule: RepeatRule(.week, mask: 36)),
        Entry(ru: "Полить цветы", en: "Water the plants", icon: "🌱", color: "#4CD964", rule: RepeatRule(.days, n: 3)),
        Entry(ru: "Сменить постельное бельё", en: "Change the bedding", icon: "sf:bed.double.fill", color: "#BF5AF2", rule: RepeatRule(.week, n: 2, mask: 64)),
    ])

    private static let work = TaskPack(id: "work", ru: "Работа", en: "Work", icon: "sf:briefcase.fill", color: "#0A84FF", entries: [
        Entry(ru: "Главное дело дня", en: "The main thing today", icon: "sf:star.fill", color: "#FFD60A", rule: RepeatRule(.week, mask: 31), time: at(9, 30), length: 90),
        Entry(ru: "Разобрать почту", en: "Clear the inbox", icon: "sf:envelope.fill", color: "#0A84FF", rule: RepeatRule(.week, mask: 31), time: at(11), length: 20),
        Entry(ru: "Перерыв каждый час", en: "A break every hour", icon: "sf:cup.and.saucer.fill", color: "#AC8E68", rule: RepeatRule(.week, mask: 31), goal: 6),
        Entry(ru: "План на неделю", en: "Plan the week", icon: "sf:calendar", color: "#5E5CE6", rule: RepeatRule(.week, mask: 1), time: at(9), length: 20),
        Entry(ru: "Итоги недели", en: "Week review", icon: "sf:chart.bar.fill", color: "#30D158", rule: RepeatRule(.week, mask: 16), time: at(17), length: 20),
    ])

    private static let money = TaskPack(id: "money", ru: "Финансы и документы", en: "Money and papers", icon: "sf:creditcard.fill", color: "#66D4CF", entries: [
        Entry(ru: "Оплатить коммунальные", en: "Pay utilities", icon: "sf:lightbulb.fill", color: "#FFD60A", rule: RepeatRule(.month)),
        Entry(ru: "Записать расходы", en: "Log spending", icon: "sf:banknote.fill", color: "#30D158"),
        Entry(ru: "Отложить деньги", en: "Save some money", icon: "💰", color: "#FF9F0A", rule: RepeatRule(.month)),
        Entry(ru: "Проверить подписки", en: "Check subscriptions", icon: "sf:repeat", color: "#5E5CE6", rule: RepeatRule(.month, n: 3)),
    ])

    private static let people = TaskPack(id: "people", ru: "Близкие", en: "People", icon: "sf:person.2.fill", color: "#FF6482", entries: [
        Entry(ru: "Позвонить родителям", en: "Call parents", icon: "sf:phone.fill", color: "#30D158", rule: RepeatRule(.week, mask: 64)),
        Entry(ru: "Время с семьёй", en: "Family time", icon: "sf:figure.2.and.child.holdinghands", color: "#FF6482", rule: RepeatRule(.quota, n: 3)),
        Entry(ru: "Написать другу", en: "Text a friend", icon: "sf:message.fill", color: "#0A84FF", rule: RepeatRule(.quota, n: 1)),
    ])
}

struct TemplatesView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var picked: Set<String> = []

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 13) {
                    let own = store.book.templates.values.sorted { $0.title < $1.title }
                    if !own.isEmpty {
                        SectionTitle(L("Мои шаблоны", "My templates"), icon: "doc.fill")
                        ForEach(own) { template($0) }
                    }
                    SectionTitle(L("Готовые наборы", "Ready-made sets"), icon: "square.stack.3d.up.fill").padding(.top, own.isEmpty ? 0 : 10)
                    PackList(picked: $picked)
                }
                .padding(.horizontal)
                .padding(.bottom, 110)
            }
            .page(L("Наборы и шаблоны", "Sets and templates"), inline: true)
            .toolbar { CloseButton() }
            .overlay(alignment: .bottom) {
                if !picked.isEmpty {
                    Button { add() } label: { Text(L("Добавить: \(picked.count)", "Add: \(picked.count)")).contentTransition(.numericText()) }
                        .buttonStyle(MainButton()).padding(.horizontal, 20).padding(.bottom, 14).shadow(color: .black.opacity(0.3), radius: 14, y: 5).transition(Motion.up)
                }
            }
        }
        .sheetStyle()
    }

    private func template(_ t: TaskItem) -> some View {
        HStack(spacing: 12) {
            IconBadge(icon: t.icon, color: t.color, size: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(t.title).font(.body.weight(.medium)).lineLimit(1)
                Text(t.details()).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Button {
                var copy = t
                copy.id = Ids.new()
                copy.from = Router.shared.taskDay
                copy.anchor = copy.from
                copy.until = copy.repeats ? nil : copy.from
                copy.subtasks = t.subtasks.map { Subtask(title: $0.title) }
                let made = copy
                dismiss()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { Router.shared.sheet = .newTask(made) }
            } label: { Image(systemName: "plus.circle.fill").font(.title2).foregroundStyle(.accent) }
                .buttonStyle(.press).accessibilityLabel(L("Создать по шаблону", "Use the template"))
        }
        .padding(12)
        .background(Color.card, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
        .contextMenu { Button(L("Удалить шаблон", "Delete template"), systemImage: "trash", role: .destructive) { Motion.run { store.deleteTemplate(t.id) } } }
    }

    private func add() {
        let n = store.addPacks(picked)
        Haptic.success()
        dismiss()
        Snack.shared.show(L("Добавлено: \(countText(n, "задача", "задачи", "задач", "", ""))", "Added: \(n)"))
        if Notifier.shared.allowed == nil { Notifier.shared.ask() }
    }
}

extension Store {
    /// Creates the tasks chosen in `PackList` and returns their number.
    func addPacks(_ picked: Set<String>) -> Int {
        var n = 0
        Motion.run {
            for p in TaskPack.all {
                for e in p.entries where picked.contains(p.id + e.id) {
                    saveTask(e.task(on: today), replacing: nil)
                    n += 1
                }
            }
        }
        return n
    }
}

/// Ready-made sets that open to choose single tasks.
struct PackList: View {
    @Binding var picked: Set<String>
    @Environment(Store.self) private var store
    @State private var open: String?

    var body: some View { ForEach(TaskPack.all) { pack($0) } }

    private func pack(_ p: TaskPack) -> some View {
        let on = open == p.id
        let count = p.entries.filter { picked.contains(p.id + $0.id) }.count
        return VStack(alignment: .leading, spacing: 11) {
            Button {
                Haptic.select()
                Motion.run { open = on ? nil : p.id }
            } label: {
                HStack(spacing: 12) {
                    IconBadge(icon: p.icon, color: p.color, size: 42)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(p.title).font(.headline)
                        Text(p.entries.prefix(3).map(\.title).joined(separator: ", ") + "…").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer()
                    if count > 0 { Text("\(count)").font(.caption.weight(.bold)).foregroundStyle(.white).padding(7).background(Color(hex: p.color), in: Circle()) }
                    Image(systemName: "chevron.down").font(.footnote.weight(.bold)).foregroundStyle(.secondary).rotationEffect(.degrees(on ? 180 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if on {
                ForEach(p.entries) { e in entry(e, p) }
                Button(count == p.entries.count ? L("Снять все", "Clear all") : L("Выбрать все", "Select all")) {
                    Motion.run {
                        for e in p.entries { if count == p.entries.count { picked.remove(p.id + e.id) } else { picked.insert(p.id + e.id) } }
                    }
                }
                .font(.subheadline.weight(.semibold))
            }
        }
        .padding(13)
        .background(Color.card, in: RoundedRectangle(cornerRadius: 19, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 19, style: .continuous).strokeBorder(on ? Color(hex: p.color).opacity(0.5) : .line, lineWidth: 1))
        .clipped()
    }

    private func entry(_ e: TaskPack.Entry, _ p: TaskPack) -> some View {
        let key = p.id + e.id
        let on = picked.contains(key)
        let exists = store.book.overview().contains { $0.title == e.title && !store.book.isEnded($0.id, today: store.today) }
        return Button {
            Haptic.select()
            Motion.run(Motion.snappy) { if picked.remove(key) == nil { picked.insert(key) } }
        } label: {
            HStack(spacing: 11) {
                CheckCircle(done: on, color: Color(hex: e.color), size: 24)
                IconView(icon: e.icon, size: 15, color: Color(hex: e.color))
                VStack(alignment: .leading, spacing: 1) {
                    Text(e.title).font(.subheadline.weight(.medium))
                    Text(exists ? L("уже есть", "already added") : e.task(on: store.today).details()).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Evening review: tick what is done, decide about the rest, note the mood.
struct ReviewView: View {
    var day: Day
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var note = ""
    @State private var finished = false

    var body: some View {
        let p = store.book.progress(day)
        let all = store.sorted(store.book.tasks(on: day).filter { !store.book.state($0.id, day).skip }, day)
        let open = all.filter { !store.book.isDone($0, day) }
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 15) {
                    HStack(spacing: 16) {
                        ZStack {
                            Ring(value: p.total == 0 ? 0 : Double(p.done) / Double(p.total), color: open.isEmpty ? .good : .accent, width: 9)
                            Rolling(text: "\(p.done)/\(p.total)", value: Double(p.done)).font(.headline)
                        }
                        .frame(width: 84, height: 84)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(Names.relative(day, today: store.today)).font(.title2.weight(.bold))
                            Text(verdict(p.done, p.total)).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    .staggered(0)
                    if !open.isEmpty {
                        SectionTitle(L("Осталось", "Left"), icon: "circle.dashed") {
                            let movable = open.filter { $0.kind == .manual }
                            if movable.count > 1 { Button(L("Всё на завтра", "All to tomorrow")) { Motion.run { store.moveTasks(movable, from: day, to: max(day, store.today) + 1) } }.font(.subheadline.weight(.semibold)) }
                        }
                        ForEach(open) { left($0) }
                    }
                    SectionTitle(L("Как прошёл день", "How was the day"), icon: "heart.fill")
                    MoodCard(day: day)
                    Card {
                        TextField(L("Пара слов о дне…", "A few words about the day…"), text: $note, axis: .vertical).lineLimit(3...8)
                    }
                    Button { finish() } label: { Text(L("Закрыть день", "Close the day")) }.buttonStyle(MainButton(color: open.isEmpty ? .good : .accent)).padding(.top, 6)
                }
                .padding(.horizontal)
                .padding(.bottom, 30)
            }
            .page(L("Итоги дня", "Day review"), inline: true)
            .toolbar { CloseButton() }
            .keyboardDone()
        }
        .sheetStyle()
        .onAppear { note = store.book.note(day) }
        .onDisappear { if finished { return }; store.setNote(day, note) }
    }

    private func verdict(_ done: Int, _ total: Int) -> String {
        if total == 0 { return L("Дел не было — тоже хорошо.", "Nothing was planned, and that is fine.") }
        let share = Double(done) / Double(total)
        if share == 1 { return L("Всё сделано. Отличный день!", "Everything is done. A great day!") }
        if share >= 0.7 { return L("Почти всё сделано, хорошая работа.", "Almost everything is done, good work.") }
        if share >= 0.4 { return L("Больше половины пути. Остальное можно перенести.", "A good part is done. Move the rest.") }
        return L("Бывает. Перенеси важное, остальное отпусти.", "It happens. Move what matters, let the rest go.")
    }

    private func left(_ t: TaskItem) -> some View {
        HStack(spacing: 11) {
            Button { if t.kind == .manual { Motion.run { store.toggleTask(t, day) } } } label: { CheckCircle(done: false, fraction: store.book.fraction(t, day), color: Color(hex: t.color)) }.buttonStyle(.plain).disabled(t.isAuto)
            VStack(alignment: .leading, spacing: 2) {
                Text(t.title).font(.body.weight(.medium)).lineLimit(2)
                if !t.details().isEmpty { Text(t.details()).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
            }
            Spacer(minLength: 4)
            if t.kind == .manual {
                icon("arrow.right", .warn, L("На завтра", "To tomorrow")) { store.moveTask(t, from: day, to: max(day, store.today) + 1) }
                icon("forward.fill", .gray, L("Пропустить", "Skip")) { store.skipTask(t, day, true) }
            }
        }
        .padding(12)
        .background(Color.card, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
        .transition(.opacity.combined(with: .scale(scale: 0.94)))
    }

    private func icon(_ name: String, _ color: Color, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button { Motion.run { action() } } label: { Image(systemName: name).font(.footnote.weight(.bold)).foregroundStyle(color).frame(width: 36, height: 36).background(color.opacity(0.15), in: Circle()) }.buttonStyle(.press).accessibilityLabel(label)
    }

    private func finish() {
        finished = true
        store.setNote(day, note)
        let p = store.book.progress(day)
        if p.total > 0 && p.done == p.total { Party.shared.start() } else { Haptic.success() }
        dismiss()
    }
}
