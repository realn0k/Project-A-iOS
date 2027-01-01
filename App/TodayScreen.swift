import SwiftUI

/// Blocks of the first screen. The user picks and orders them.
enum TodayBlock: String, CaseIterable, Identifiable {
    case tasks, training, food, water, supps, weight, mood, awards
    var id: String { rawValue }

    var title: String {
        switch self {
        case .tasks: return L("Задачи", "Tasks")
        case .training: return L("Тренировка", "Workout")
        case .food: return L("Питание", "Food")
        case .water: return L("Вода", "Water")
        case .supps: return L("Добавки", "Supplements")
        case .weight: return L("Вес тела", "Body weight")
        case .mood: return L("Настроение", "Mood")
        case .awards: return L("Ближайшая награда", "Next award")
        }
    }

    var icon: String {
        switch self {
        case .tasks: return "checklist"
        case .training: return "dumbbell.fill"
        case .food: return "fork.knife"
        case .water: return "drop.fill"
        case .supps: return "pills.fill"
        case .weight: return "scalemass.fill"
        case .mood: return "face.smiling.fill"
        case .awards: return "trophy.fill"
        }
    }

    var color: String {
        switch self {
        case .tasks: return "#0A84FF"
        case .training: return "#FF453A"
        case .food: return "#FF9F0A"
        case .water: return "#64D2FF"
        case .supps: return "#BF5AF2"
        case .weight: return "#AC8E68"
        case .mood: return "#FFD60A"
        case .awards: return "#30D158"
        }
    }
}

struct TodayScreen: View {
    @Environment(Store.self) private var store
    @Environment(Prefs.self) private var prefs
    @State private var router = Router.shared
    @State private var arranging = false

    var body: some View {
        let blocks = prefs.todayBlocks.compactMap(TodayBlock.init(rawValue:))
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    TodayHero().staggered(0)
                    QuickActions().staggered(1)
                    if Clock.minutes(of: Date()) >= 20 * 60 { review.staggered(2) }
                    ForEach(Array(blocks.enumerated()), id: \.element) { i, b in
                        block(b).staggered(i + 2).softEdges().transition(Motion.pop)
                    }
                    Button { arranging = true } label: { Label(L("Настроить экран", "Arrange this screen"), systemImage: "square.grid.2x2").font(.subheadline.weight(.medium)).foregroundStyle(.secondary).padding(12) }
                    Color.clear.frame(height: TabBar.height + 16)
                }
                .padding(.horizontal)
                .animation(Motion.spring, value: blocks)
            }
            .refreshable {
                store.newDay()
                await Sync.shared.refresh()
            }
            .page(greeting)
            .toolbar { SettingsButton() }
            .sheet(isPresented: $arranging) { NavigationStack { TodayArrange().toolbar { CloseButton() } }.sheetStyle([.medium, .large]) }
        }
    }

    /// The large title is one line and does not shrink, so the longest greeting that fits is taken.
    private var greeting: String {
        let name = (store.profile["name"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return hello }
        let font = UIFont.systemFont(ofSize: UIFont.preferredFont(forTextStyle: .largeTitle).pointSize, weight: .bold)
        let room = UIScreen.main.bounds.width - 46
        let fitting = ["\(hello), \(name)", L("Привет, \(name)", "Hi, \(name)")].first { ($0 as NSString).size(withAttributes: [.font: font]).width < room }
        return fitting ?? hello
    }

    private var hello: String {
        switch Clock.minutes(of: Date()) / 60 {
        case 5..<12: return L("Доброе утро", "Good morning")
        case 12..<18: return L("Добрый день", "Good afternoon")
        case 18..<23: return L("Добрый вечер", "Good evening")
        default: return L("Доброй ночи", "Good night")
        }
    }

    @ViewBuilder
    private func block(_ b: TodayBlock) -> some View {
        switch b {
        case .tasks: TodayTasks()
        case .training: TodayWorkout()
        case .food: TodayFood()
        case .water: WaterCard(value: store.totals(store.today)[Metric.water.rawValue], goal: store.goal(.water), add: { store.addQuick(.water, $0, store.today) }, more: { router.foodDay = store.today; router.go(.food) })
        case .supps: TodaySupps()
        case .weight: TodayWeight()
        case .mood: MoodCard(day: store.today)
        case .awards: TodayAward()
        }
    }

    private var review: some View {
        Button { router.sheet = .review(store.today) } label: {
            HStack(spacing: 13) {
                Image(systemName: "moon.stars.fill").font(.title2).foregroundStyle(.white)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Подвести итоги дня", "Review the day")).font(.headline)
                    Text(L("Отметить сделанное и перенести остальное", "Tick what is done and move the rest")).font(.caption).opacity(0.85)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption.weight(.bold))
            }
            .foregroundStyle(.white)
            .padding(15)
            .background(LinearGradient(colors: [Color(hex: "#5E5CE6"), Color(hex: "#312E81")], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: CGFloat(prefs.corners), style: .continuous))
        }
        .buttonStyle(.press)
    }
}

// MARK: Rings

/// Rings of the day: tasks, workout, food and supplements, one inside another.
struct TodayHero: View {
    @Environment(Store.self) private var store

    private struct Part: Identifiable {
        var id: String
        var title: String
        var text: String
        var value: Double
        var color: Color
        var tab: TabID
    }

    private var parts: [Part] {
        let day = store.today
        var out: [Part] = []
        let t = store.book.progress(day)
        out.append(Part(id: "tasks", title: L("Задачи", "Tasks"), text: t.total == 0 ? L("нет", "none") : "\(t.done)/\(t.total)", value: t.total == 0 ? 0 : Double(t.done) / Double(t.total), color: .accent, tab: .tasks))
        let w = store.workoutProgress(day)
        let rest = w.total == 0
        out.append(Part(id: "work", title: L("Тренировка", "Workout"), text: rest ? L("отдых", "rest") : "\(w.done)/\(w.total)", value: rest ? 0 : Double(w.done) / Double(w.total), color: Color(hex: "#FF453A"), tab: .training))
        if let m = store.tracked.first(where: { !$0.isLimit && $0 != .water }) {
            let v = store.totals(day)[m.rawValue], g = store.goal(m)
            out.append(Part(id: "food", title: m.title, text: g > 0 ? "\(Fmt.whole(v))/\(Fmt.whole(g))" : "\(Fmt.whole(v)) \(m.unit)", value: g > 0 ? v / g : 0, color: Color(hex: "#FF9F0A"), tab: .food))
        }
        let s = store.suppProgress(day)
        if s.total > 0 { out.append(Part(id: "supp", title: L("Добавки", "Supplements"), text: "\(s.done)/\(s.total)", value: Double(s.done) / Double(s.total), color: Color(hex: "#BF5AF2"), tab: .supps)) }
        return out
    }

    var body: some View {
        let list = parts
        let streak = store.book.perfectStreak(today: store.today)
        Card {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("\(Names.weekdays[store.today.weekday]), \(Names.dayMonth(store.today, today: store.today))").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                    Spacer()
                    if streak > 1 {
                        Label(countText(streak, "день", "дня", "дней", "day", "days"), systemImage: "flame.fill").labelStyle(TightLabel()).font(.caption.weight(.bold)).foregroundStyle(Color.warn).padding(.horizontal, 10).padding(.vertical, 5).background(Color.warn.opacity(0.14), in: Capsule())
                            .accessibilityLabel(L("Все задачи сделаны \(streak) дней подряд", "All tasks done \(streak) days in a row"))
                    }
                }
                HStack(spacing: 20) {
                    ZStack {
                        ForEach(Array(list.enumerated()), id: \.element.id) { i, p in
                            Ring(value: p.value, color: p.color, width: 11).padding(CGFloat(i) * 14)
                        }
                    }
                    .frame(width: 142, height: 142)
                    VStack(alignment: .leading, spacing: 11) {
                        ForEach(list) { p in
                            Button { open(p.tab) } label: {
                                HStack(spacing: 9) {
                                    Circle().fill(p.color.gradient).frame(width: 9, height: 9)
                                    VStack(alignment: .leading, spacing: 0) {
                                        Text(p.title).font(.caption).foregroundStyle(.secondary)
                                        Text(p.text).font(.headline).monospacedDigit().contentTransition(.numericText()).lineLimit(1).minimumScaleFactor(0.7)
                                    }
                                    Spacer(minLength: 0)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.press)
                        }
                    }
                }
            }
        }
    }

    private func open(_ t: TabID) {
        let r = Router.shared
        r.taskDay = store.today
        r.trainingDay = store.today
        r.foodDay = store.today
        Haptic.select()
        r.go(t)
    }
}

struct QuickActions: View {
    @Environment(Store.self) private var store

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 9) {
                button(L("Задача", "Task"), "plus", "#0A84FF") { Router.shared.sheet = .newTask(store.blankTask(store.today)) }
                button(L("Еда", "Food"), "fork.knife", "#FF9F0A") { Router.shared.sheet = .addFood(store.today) }
                button(L("Вес", "Weight"), "scalemass.fill", "#AC8E68") { Router.shared.sheet = .weight }
                button(L("Фокус", "Focus"), "scope", "#5E5CE6") { Router.shared.sheet = .focus(nil) }
                button(L("Дневник", "Journal"), "book.closed.fill", "#30D158") { Router.shared.sheet = .journal(store.today) }
                button(L("Медитация", "Meditate"), "leaf.fill", "#66D4CF") { Router.shared.sheet = .meditation }
                button(L("Замеры", "Measure"), "ruler.fill", "#64D2FF") { Router.shared.sheet = .measures }
            }
            .padding(.horizontal)
        }
        .padding(.horizontal, -16)
    }

    private func button(_ title: String, _ icon: String, _ color: String, _ action: @escaping () -> Void) -> some View {
        Button { Haptic.tap(); action() } label: {
            HStack(spacing: 7) {
                Image(systemName: icon).font(.footnote.weight(.bold)).foregroundStyle(Color(hex: color))
                Text(title).font(.subheadline.weight(.medium))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color.card, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.line, lineWidth: 1))
        }
        .buttonStyle(.press)
    }
}

// MARK: Blocks

/// Heading of a block that opens its tab.
struct BlockTitle: View {
    var block: TodayBlock
    var note: String = ""
    var open: () -> Void

    var body: some View {
        Button { Haptic.select(); open() } label: {
            HStack(spacing: 8) {
                Image(systemName: block.icon).font(.footnote.weight(.bold)).foregroundStyle(Color(hex: block.color))
                Text(block.title).font(.headline)
                Spacer(minLength: 6)
                if !note.isEmpty { Text(note).font(.caption).foregroundStyle(.secondary).monospacedDigit().contentTransition(.numericText()) }
                Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
    }
}

struct TodayTasks: View {
    @Environment(Store.self) private var store

    var body: some View {
        let day = store.today
        let open = store.taskSections(day).open.flatMap(\.items)
        let p = store.book.progress(day)
        let late = store.book.overdue(today: day).count
        VStack(alignment: .leading, spacing: 9) {
            BlockTitle(block: .tasks, note: p.total == 0 ? "" : L("\(p.done) из \(p.total)", "\(p.done) of \(p.total)")) { go() }.padding(.horizontal, 4)
            if late > 0 {
                Button { go() } label: {
                    Label(countText(late, "просроченная задача", "просроченные задачи", "просроченных задач", "overdue task", "overdue tasks"), systemImage: "clock.badge.exclamationmark.fill").font(.footnote.weight(.semibold)).foregroundStyle(Color.warn).frame(maxWidth: .infinity, alignment: .leading).padding(11).background(Color.warn.opacity(0.12), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                }
                .buttonStyle(.press)
            }
            ForEach(open.prefix(5)) { t in
                TaskRow(task: t, day: day) { Router.shared.sheet = .task(t.id, day) }.transition(Motion.pop)
            }
            if open.count > 5 { Button(L("Ещё \(open.count - 5)", "\(open.count - 5) more")) { go() }.font(.subheadline.weight(.semibold)).padding(.leading, 6) }
            if open.isEmpty {
                HStack(spacing: 12) {
                    Image(systemName: p.total == 0 ? "sparkles" : "party.popper.fill").font(.title3).foregroundStyle(p.total == 0 ? Color.accent : .good)
                    Text(p.total == 0 ? L("На сегодня дел нет", "Nothing planned for today") : L("Всё сделано!", "All done!")).font(.subheadline.weight(.medium))
                    Spacer()
                    Button(L("Добавить", "Add")) { Router.shared.sheet = .newTask(store.blankTask(day)) }.font(.subheadline.weight(.semibold))
                }
                .padding(14)
                .background(Color.card, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(Color.line, lineWidth: 1))
            }
        }
        .animation(Motion.spring, value: open.map(\.id))
    }

    private func go() {
        Router.shared.taskDay = store.today
        Router.shared.go(.tasks)
    }
}

struct TodayWorkout: View {
    @Environment(Store.self) private var store

    var body: some View {
        let day = store.today
        let list = store.exercises(day)
        let p = store.workoutProgress(day)
        Card {
            VStack(alignment: .leading, spacing: 13) {
                BlockTitle(block: .training, note: list.isEmpty ? "" : "\(p.done)/\(p.total)") { go() }
                if list.isEmpty { rest } else {
                    HStack(spacing: 14) {
                        ZStack {
                            Ring(value: Double(p.done) / Double(max(1, p.total)), color: p.done == p.total ? .good : Color(hex: TodayBlock.training.color), width: 7)
                            Image(systemName: p.done == p.total ? "checkmark" : "dumbbell.fill").font(.headline).foregroundStyle(p.done == p.total ? Color.good : .primary).contentTransition(.symbolEffect(.replace))
                        }
                        .frame(width: 58, height: 58)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(store.workoutTitle(day)).font(.headline)
                            Text("\(countText(list.count, "упражнение", "упражнения", "упражнений", "exercise", "exercises")) · \(Fmt.duration(minutes: store.minutes(list)))").font(.caption).foregroundStyle(.secondary)
                            Text(list.prefix(3).compactMap { store.library[$0.exId]?.title }.joined(separator: ", ")).font(.caption).foregroundStyle(.tertiary).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    if p.done < p.total {
                        Button {
                            if !store.training { store.startWorkout(day) }
                            go()
                        } label: { Label(store.training ? L("Продолжить", "Continue") : L("Начать тренировку", "Start the workout"), systemImage: "play.fill") }
                            .buttonStyle(MainButton())
                    } else {
                        Button { Router.shared.finishedDay = day } label: { Label(L("Итоги", "Summary"), systemImage: "chart.bar.fill") }.buttonStyle(MainButton(color: .good, filled: false))
                    }
                }
            }
        }
    }

    private var rest: some View {
        let next = (1...14).map { store.today + $0 }.first { !store.actual($0).isRest }
        return HStack(spacing: 13) {
            Image(systemName: "bed.double.fill").font(.title2).foregroundStyle(Color(hex: "#64D2FF"))
            VStack(alignment: .leading, spacing: 2) {
                Text(L("День отдыха", "Rest day")).font(.headline)
                if let next { Text(L("Дальше: \(store.workoutTitle(next)), \(Names.relative(next, today: store.today).lowercased())", "Next: \(store.workoutTitle(next)), \(Names.relative(next, today: store.today).lowercased())")).font(.caption).foregroundStyle(.secondary) }
            }
        }
    }

    private func go() {
        Router.shared.trainingDay = store.today
        Router.shared.go(.training)
    }
}

struct TodayFood: View {
    @Environment(Store.self) private var store

    var body: some View {
        let t = store.totals(store.today)
        let list = store.tracked.filter { $0 != .water }
        Card {
            VStack(alignment: .leading, spacing: 13) {
                BlockTitle(block: .food) { Router.shared.foodDay = store.today; Router.shared.go(.food) }
                ForEach(list.prefix(4)) { m in
                    let v = t[m.rawValue], g = store.goal(m)
                    VStack(spacing: 5) {
                        HStack {
                            Text(m.title).font(.subheadline)
                            Spacer()
                            Rolling(text: g > 0 ? "\(Fmt.whole(v)) / \(Fmt.whole(g)) \(m.unit)" : "\(Fmt.whole(v)) \(m.unit)", value: v).font(.subheadline.weight(.semibold))
                        }
                        Bar(value: g > 0 ? v / g : 0, color: g > 0 && v >= g && !m.isLimit ? .good : Color(hex: m.color), height: 8)
                    }
                }
                Button { Router.shared.sheet = .addFood(store.today) } label: { Label(L("Добавить еду", "Add food"), systemImage: "plus") }.buttonStyle(MainButton(color: Color(hex: TodayBlock.food.color), filled: false))
            }
        }
    }
}

struct TodaySupps: View {
    @Environment(Store.self) private var store

    private struct Intake: Identifiable {
        var item: Supplement
        var index: Int
        var time: String
        var id: String { "\(item.id)|\(index)" }
    }

    var body: some View {
        let day = store.today
        let p = store.suppProgress(day)
        let list = intakes(day)
        if p.total > 0 {
            Card {
                VStack(alignment: .leading, spacing: 12) {
                    BlockTitle(block: .supps, note: "\(p.done)/\(p.total)") { Router.shared.go(.supps) }
                    Flow(spacing: 8) {
                        ForEach(list) { i in
                            let on = store.taken(i.item, day).contains(i.index)
                            Button { Motion.run(Motion.bouncy) { store.toggleIntake(i.item, i.index, day) } } label: {
                                HStack(spacing: 7) {
                                    Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? Color.good : .secondary).contentTransition(.symbolEffect(.replace))
                                    Text(i.item.name).font(.subheadline.weight(.medium)).strikethrough(on, color: .secondary).lineLimit(1)
                                    if !i.time.isEmpty { Text(i.time).font(.caption).foregroundStyle(.secondary).monospacedDigit() }
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 9)
                                .background(on ? Color.good.opacity(0.13) : Color.raised, in: Capsule())
                            }
                            .buttonStyle(.press)
                        }
                    }
                }
            }
        }
    }

    private func intakes(_ day: Day) -> [Intake] {
        var out: [Intake] = []
        for s in store.supplements {
            let p = store.plan(s, day)
            guard p.scheduled else { continue }
            for (i, t) in p.times.enumerated() { out.append(Intake(item: s, index: i, time: s.anyTime ? "" : t)) }
        }
        return out.sorted { ($0.time.isEmpty ? "99" : $0.time, $0.item.name) < ($1.time.isEmpty ? "99" : $1.time, $1.item.name) }
    }
}

struct TodayWeight: View {
    @Environment(Store.self) private var store

    var body: some View {
        let days = store.weights.keys.sorted().suffix(20)
        let values = days.compactMap { store.weights[$0] }
        Card {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Label(TodayBlock.weight.title, systemImage: TodayBlock.weight.icon).labelStyle(TightLabel()).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    if let v = store.bodyWeight { Rolling(text: "\(Fmt.num(v)) \(L("кг", "kg"))", value: v).font(.title2.weight(.bold)) } else { Text(L("Нет записей", "No entries")).font(.headline) }
                    if let last = days.last { Text(Names.relative(last, today: store.today)).font(.caption).foregroundStyle(store.today - last > 13 ? Color.warn : .secondary) }
                }
                Spacer()
                if values.count > 1 { Sparkline(values: values, color: .accent).frame(width: 84, height: 34) }
                Button { Router.shared.sheet = .weight } label: { Image(systemName: "plus").font(.headline).frame(width: 42, height: 42).background(Color.accent.opacity(0.15), in: Circle()) }
                    .buttonStyle(.press)
                    .accessibilityLabel(L("Записать вес", "Log weight"))
            }
        }
    }
}

struct TodayAward: View {
    @Environment(Store.self) private var store
    @State private var next: Award?

    var body: some View {
        VStack {
            if let a = next {
                Button { Router.shared.sheet = .awards } label: {
                    Card {
                        HStack(spacing: 14) {
                            AwardBadge(award: a, size: 54)
                            VStack(alignment: .leading, spacing: 5) {
                                Text(a.title).font(.subheadline.weight(.semibold))
                                Text(a.about).font(.caption).foregroundStyle(.secondary)
                                HStack(spacing: 8) {
                                    Bar(value: a.share, color: Color(hex: a.color), height: 6)
                                    Text("\(a.value)/\(a.goal)").font(.caption.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
                .buttonStyle(.press)
            }
        }
        // Counting every award is slow, so it waits until the screen is shown.
        .task(id: "\(store.today.ordinal)|\(Router.shared.tab == .today)") {
            guard Router.shared.tab == .today else { return }
            let best = Awards.all(store.awardFacts()).filter { !$0.got }.max { $0.share < $1.share }
            Motion.run { next = best }
        }
    }
}

// MARK: Arranging

struct TodayArrange: View {
    @Environment(Prefs.self) private var prefs

    var body: some View {
        let on = prefs.todayBlocks.compactMap(TodayBlock.init(rawValue:))
        let off = TodayBlock.allCases.filter { !on.contains($0) }
        List {
            Section {
                ForEach(on) { b in row(b, true) }
                    .onMove { from, to in
                        var list = on
                        list.move(fromOffsets: from, toOffset: to)
                        prefs.todayBlocks = list.map(\.rawValue)
                    }
            } header: { Text(L("На экране", "Shown")) } footer: { Text(L("Удерживай и тяни, чтобы поменять порядок.", "Hold and drag to reorder.")) }
            .rowBackground()
            if !off.isEmpty { Section(L("Скрыто", "Hidden")) { ForEach(off) { b in row(b, false) } }.rowBackground() }
        }
        .page(L("Экран «Сегодня»", "Today screen"), inline: true)
        .animation(Motion.spring, value: prefs.todayBlocks)
    }

    private func row(_ b: TodayBlock, _ on: Bool) -> some View {
        HStack(spacing: 13) {
            IconBadge(icon: "sf:" + b.icon, color: b.color, size: 34)
            Text(b.title)
            Spacer()
            Button {
                Haptic.select()
                Motion.run { if on { prefs.todayBlocks.removeAll { $0 == b.rawValue } } else { prefs.todayBlocks.append(b.rawValue) } }
            } label: { Image(systemName: on ? "minus.circle.fill" : "plus.circle.fill").font(.title3).foregroundStyle(on ? Color.bad : .good) }
                .buttonStyle(.plain)
                .accessibilityLabel(on ? L("Убрать", "Remove") : L("Добавить", "Add"))
        }
    }
}
