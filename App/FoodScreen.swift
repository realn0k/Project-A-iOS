import SwiftUI

struct FoodScreen: View {
    @Environment(Store.self) private var store
    @State private var router = Router.shared
    @State private var quick: Metric?
    @State private var editing: FoodEntry?
    @State private var goals = false

    private var day: Day { router.foodDay }

    var body: some View {
        let totals = store.totals(day)
        let list = store.food[day] ?? []
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    WeekStrip(day: $router.foodDay, progress: progress, marked: { !(store.food[$0]?.isEmpty ?? true) })
                    VStack(spacing: 14) {
                        title
                        if store.tracked.isEmpty {
                            EmptyState(icon: "fork.knife", title: L("Ничего не отслеживается", "Nothing is tracked"), text: L("Выбери, что считать: белок, калории, воду…", "Choose what to count: protein, calories, water…"), button: L("Выбрать", "Choose")) { goals = true }
                        } else {
                            MacroCard(day: day, totals: totals) { quick = $0 }
                            if store.tracked.contains(.water) { WaterCard(value: totals[Metric.water.rawValue], goal: store.goal(.water), add: { store.addQuick(.water, $0, day) }, more: { quick = .water }) }
                        }
                        if needsProfile { profileHint }
                        meals(list)
                        fromSupplements
                    }
                    .swipeDays($router.foodDay)
                    if !store.tracked.isEmpty && !store.food.isEmpty { FoodHistory(end: day) { d in Motion.run { router.foodDay = d } } }
                    Color.clear.frame(height: TabBar.height + 84)
                }
                .padding(.horizontal)
            }
            .page(L("Питание", "Food"), inline: true)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button { goals = true } label: { Image(systemName: "slider.horizontal.3") }.accessibilityLabel(L("Нормы", "Goals")) }
                SettingsButton()
            }
            .overlay(alignment: .bottomTrailing) {
                Button { Haptic.tap(); router.sheet = .addFood(day) } label: {
                    Label(L("Добавить еду", "Add food"), systemImage: "plus").labelStyle(TightLabel()).font(.body.weight(.semibold)).foregroundStyle(.white).padding(.horizontal, 20).padding(.vertical, 15).background(Color.accent.gradient, in: Capsule()).shadow(color: .black.opacity(0.3), radius: 11, y: 5)
                }
                .buttonStyle(.press)
                .padding(.trailing, 16)
                .padding(.bottom, TabBar.height + 14)
            }
            .sheet(item: $quick) { QuickMetric(metric: $0, day: day) }
            .sheet(item: $editing) { EntryEditor(entry: $0, day: day, isNew: false) }
            .sheet(isPresented: $goals) { NavigationStack { NormsView().toolbar { CloseButton() } }.sheetStyle() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .tabTapped)) { note in
            if note.object as? String == TabID.food.rawValue { Motion.run { router.foodDay = store.today } }
        }
    }

    private func progress(_ d: Day) -> Double? {
        guard d <= store.today, let m = store.tracked.first(where: { !$0.isLimit }) else { return nil }
        let g = store.goal(m)
        let v = store.totals(d)[m.rawValue]
        return g > 0 && v > 0 ? v / g : nil
    }

    private var title: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(Names.relative(day, today: store.today)).font(.title2.weight(.bold)).contentTransition(.numericText())
                Text("\(Names.weekdays[day.weekday]), \(Names.dayMonth(day, today: store.today))").font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            if let m = store.tracked.first(where: { !$0.isLimit }) {
                let n = store.goalStreak(m)
                if n > 1 {
                    Label(countText(n, "день", "дня", "дней", "day", "days"), systemImage: "flame.fill").labelStyle(TightLabel()).font(.subheadline.weight(.semibold)).foregroundStyle(Color.warn).padding(.horizontal, 12).padding(.vertical, 7).background(Color.warn.opacity(0.14), in: Capsule())
                        .accessibilityLabel(L("Норма \(n) дней подряд", "Goal reached \(n) days in a row"))
                }
            }
            Menu {
                if !(store.food[day - 1]?.isEmpty ?? true) { Button(L("Повторить вчерашнее", "Copy yesterday"), systemImage: "plus.square.on.square") { Motion.run { store.copyFood(from: day - 1, to: day) } } }
                if day != store.today { Button(L("К сегодняшнему дню", "Back to today"), systemImage: "arrow.uturn.backward") { Motion.run { router.foodDay = store.today } } }
                Button(L("Нормы и что считать", "Goals and what to count"), systemImage: "slider.horizontal.3") { goals = true }
                if !(store.food[day]?.isEmpty ?? true) { Button(L("Очистить день", "Clear the day"), systemImage: "trash", role: .destructive) { Motion.run { store.clearFood(day) } } }
            } label: { Image(systemName: "ellipsis.circle").font(.title3) }
                .accessibilityLabel(L("Действия с днём", "Day actions"))
        }
    }

    private var needsProfile: Bool { store.norms.weight <= 0 || store.norms.number("height") <= 0 }

    private var profileHint: some View {
        Button { goals = true } label: {
            HStack(spacing: 12) {
                Image(systemName: "person.crop.circle.badge.questionmark.fill").font(.title2).foregroundStyle(.accent)
                Text(L("Укажи вес, рост и возраст — посчитаю твою норму.", "Add your weight, height and age to get your goals.")).font(.subheadline).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.tertiary)
            }
            .padding(14)
            .background(Color.accent.opacity(0.1), in: RoundedRectangle(cornerRadius: 17, style: .continuous))
        }
        .buttonStyle(.press)
    }

    // MARK: Entries

    private struct Meal: Identifiable {
        var id: Int
        var title: String
        var icon: String
        var items: [FoodEntry]
    }

    private func split(_ list: [FoodEntry]) -> [Meal] {
        var out = [
            Meal(id: 0, title: L("Завтрак", "Breakfast"), icon: "sunrise.fill", items: []), Meal(id: 1, title: L("Обед", "Lunch"), icon: "sun.max.fill", items: []),
            Meal(id: 2, title: L("Перекус", "Snack"), icon: "carrot.fill", items: []), Meal(id: 3, title: L("Ужин", "Dinner"), icon: "moon.fill", items: []),
            Meal(id: 4, title: L("Без времени", "No time"), icon: "clock.badge.questionmark.fill", items: []),
        ]
        for e in list.sorted(by: { (Clock.parse($0.time) ?? 0) < (Clock.parse($1.time) ?? 0) }) {
            guard let m = Clock.parse(e.time) else {
                out[4].items.append(e)
                continue
            }
            switch m {
            case 240..<660: out[0].items.append(e)
            case 660..<960: out[1].items.append(e)
            case 960..<1080: out[2].items.append(e)
            default: out[3].items.append(e)
            }
        }
        return out.filter { !$0.items.isEmpty }
    }

    @ViewBuilder
    private func meals(_ list: [FoodEntry]) -> some View {
        if list.isEmpty {
            let before = store.food[day - 1] ?? []
            EmptyState(icon: "takeoutbag.and.cup.and.straw.fill", title: L("Записей нет", "No entries"), text: L("Добавь еду из таблицы, по штрихкоду или просто числом.", "Add food from the table, by barcode or as a number."),
                       button: before.isEmpty ? nil : L("Повторить вчерашнее", "Copy yesterday")) { Motion.run { store.copyFood(from: day - 1, to: day) } }
        }
        ForEach(split(list)) { meal in
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(meal.title, icon: meal.icon) {
                    let k = meal.items.reduce(0) { $0 + $1.value(.kcal) }
                    if k > 0 { Text("\(Fmt.whole(k)) \(Metric.kcal.unit)").font(.caption).foregroundStyle(.secondary).monospacedDigit() }
                }
                VStack(spacing: 0) {
                    ForEach(meal.items) { e in
                        row(e)
                        if e.id != meal.items.last?.id { Divider().padding(.leading, 58) }
                    }
                }
                .background(Color.card, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(Color.line, lineWidth: 1))
            }
            .transition(Motion.pop)
        }
        .animation(Motion.spring, value: list)
    }

    private func row(_ e: FoodEntry) -> some View {
        let main = e.name.isEmpty ? Metric.allCases.first { e.value($0) > 0 } : nil
        return Button { editing = e } label: {
            HStack(spacing: 12) {
                Text(e.time).font(.caption.weight(.medium)).foregroundStyle(.secondary).monospacedDigit().frame(width: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text(main?.title ?? e.name).font(.subheadline.weight(.medium)).multilineTextAlignment(.leading)
                    Text(EntryText.values(e, store.tracked)).font(.caption).foregroundStyle(.secondary).monospacedDigit().lineLimit(1)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .contextMenu {
            Button(L("Изменить", "Edit"), systemImage: "pencil") { editing = e }
            Button(L("Повторить", "Repeat"), systemImage: "plus.square.on.square") { store.addFood(FoodEntry(time: Clock.text(Clock.minutes(of: Date())), name: e.name, values: e.values), day) }
            if day != store.today { Button(L("Добавить в сегодня", "Add to today"), systemImage: "calendar.badge.plus") { store.addFood(FoodEntry(time: e.time, name: e.name, values: e.values), store.today) } }
            Divider()
            Button(L("Удалить", "Delete"), systemImage: "trash", role: .destructive) { Motion.run { store.deleteFood(e, day) } }
        }
    }

    @ViewBuilder
    private var fromSupplements: some View {
        let t = store.suppTotals(day)
        let parts = store.tracked.filter { t[$0.rawValue] > 0 }.map { "\($0.title.lowercased()) \(Fmt.num(t[$0.rawValue], 0))\u{00A0}\($0.unit)" }
        if !parts.isEmpty {
            Label(L("Из добавок: ", "From supplements: ") + parts.joined(separator: ", "), systemImage: "pills.fill").font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 4)
        }
    }
}

enum EntryText {
    static func values(_ e: FoodEntry, _ tracked: [Metric]) -> String {
        var out: [String] = []
        for m in Metric.allCases where tracked.contains(m) || m == .kcal || m == .protein {
            let v = e.value(m)
            if v > 0 { out.append(m == .kcal || m == .water ? "\(Fmt.whole(v)) \(m.unit)" : "\(m.title.prefix(1)) \(Fmt.num(v)) \(m.unit)") }
        }
        return out.joined(separator: " · ")
    }
}

/// The big ring of the first value and bars of the rest.
struct MacroCard: View {
    var day: Day
    var totals: [Double]
    var tap: (Metric) -> Void
    @Environment(Store.self) private var store

    var body: some View {
        let list = store.tracked.filter { $0 != .water }
        if let main = list.first {
            Card {
                HStack(spacing: 18) {
                    Button { tap(main) } label: { ring(main) }.buttonStyle(.press)
                    VStack(spacing: 13) {
                        ForEach(list.dropFirst()) { m in Button { tap(m) } label: { line(m) }.buttonStyle(.press) }
                        if list.count == 1 { hint(main) }
                    }
                }
            }
        }
    }

    private func ring(_ m: Metric) -> some View {
        let v = totals[m.rawValue], g = store.goal(m), color = tint(m, v, g)
        return ZStack {
            Ring(value: g > 0 ? v / g : (v > 0 ? 1 : 0), color: color, width: 12)
            VStack(spacing: 1) {
                Image(systemName: m.icon).font(.footnote.weight(.bold)).foregroundStyle(color)
                Rolling(text: Fmt.whole(v), value: v).font(.system(size: 27, weight: .bold, design: .rounded)).minimumScaleFactor(0.6).lineLimit(1)
                Text(g > 0 ? L("из \(Fmt.whole(g)) \(m.unit)", "of \(Fmt.whole(g)) \(m.unit)") : m.unit).font(.caption2).foregroundStyle(.secondary)
            }
            .padding(14)
        }
        .frame(width: 130, height: 130)
        .accessibilityElement()
        .accessibilityLabel("\(m.title): \(Fmt.whole(v)) \(m.unit)")
    }

    private func line(_ m: Metric) -> some View {
        let v = totals[m.rawValue], g = store.goal(m)
        return VStack(spacing: 5) {
            HStack(spacing: 5) {
                Image(systemName: m.icon).font(.caption2.weight(.bold)).foregroundStyle(Color(hex: m.color))
                Text(m.title).font(.caption.weight(.medium))
                Spacer(minLength: 2)
                Rolling(text: g > 0 ? "\(Fmt.whole(v)) / \(Fmt.whole(g))" : "\(Fmt.whole(v)) \(m.unit)", value: v).font(.caption.weight(.semibold))
            }
            Bar(value: g > 0 ? v / g : 0, color: tint(m, v, g), height: 7)
        }
        .contentShape(Rectangle())
    }

    private func hint(_ m: Metric) -> some View {
        let left = store.goal(m) - totals[m.rawValue]
        return VStack(alignment: .leading, spacing: 4) {
            Text(m.title).font(.headline)
            if store.goal(m) > 0 { Text(left > 0 ? L("Осталось \(Fmt.whole(left)) \(m.unit)", "\(Fmt.whole(left)) \(m.unit) left") : L("Норма набрана", "Goal reached")).font(.subheadline).foregroundStyle(left > 0 ? Color.secondary : .good) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func tint(_ m: Metric, _ v: Double, _ g: Double) -> Color {
        guard g > 0 else { return Color(hex: m.color) }
        if m.isLimit { return v > g ? .bad : Color(hex: m.color) }
        if m == .kcal && v > g * 1.12 { return .bad }
        return v >= g ? .good : Color(hex: m.color)
    }
}

/// Wave that rises with the water drunk.
struct WaterCard: View {
    var value: Double
    var goal: Double
    var add: (Double) -> Void
    var more: () -> Void
    @Environment(\.tabShown) private var shown
    @State private var level = 0.0
    @State private var splash = 0

    private let color = Color(hex: "#64D2FF")

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: CGFloat(Prefs.shared.corners), style: .continuous)
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Label(Metric.water.title, systemImage: "drop.fill").labelStyle(TightLabel()).font(.subheadline.weight(.semibold)).foregroundStyle(color)
                    Rolling(text: "\(Fmt.whole(value)) \(Metric.water.unit)", value: value).font(.system(size: 28, weight: .bold, design: .rounded))
                    if goal > 0 { Text(value >= goal ? L("Норма выпита", "Goal reached") : L("из \(Fmt.whole(goal)) мл", "of \(Fmt.whole(goal)) ml")).font(.caption).foregroundStyle(.secondary) }
                }
                Spacer()
                Image(systemName: "drop.fill").font(.system(size: 30)).foregroundStyle(color.gradient).symbolEffect(.bounce, value: splash)
            }
            HStack(spacing: 8) {
                ForEach(Metric.water.quick, id: \.self) { v in
                    Button {
                        splash += 1
                        Motion.run { add(v) }
                    } label: { Text("+\(Int(v))").font(.subheadline.weight(.bold)).monospacedDigit().frame(maxWidth: .infinity).padding(.vertical, 10).background(.ultraThinMaterial, in: Capsule()) }
                }
                Button(action: more) { Image(systemName: "ellipsis").font(.subheadline.weight(.bold)).frame(width: 46).padding(.vertical, 13).background(.ultraThinMaterial, in: Capsule()) }.accessibilityLabel(L("Другое количество", "Other amount"))
            }
            .buttonStyle(.press)
        }
        .padding(16)
        .background { water.clipShape(shape) }
        .background(Color.card, in: shape)
        .overlay(shape.strokeBorder(Color.line, lineWidth: 1))
        .onAppear { level = share }
        .onChange(of: value) { _, _ in withAnimation(Motion.on ? .spring(response: 1.1, dampingFraction: 0.6) : nil) { level = share } }
    }

    private var share: Double { goal > 0 ? min(1, value / goal) : min(1, value / 2000) }

    @ViewBuilder
    private var water: some View {
        if Motion.full {
            // Slow waves need few frames.
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !shown)) { time in
                let t = time.date.timeIntervalSinceReferenceDate
                ZStack {
                    Wave(level: level, phase: t * 1.3, height: 5).fill(color.opacity(0.14))
                    Wave(level: level, phase: t * 1.9 + 2, height: 4).fill(color.opacity(0.18))
                }
            }
        } else {
            Wave(level: level, phase: 0, height: 0).fill(color.opacity(0.2))
        }
    }
}

struct Wave: Shape {
    var level: Double
    var phase: Double
    var height: Double

    var animatableData: Double {
        get { level }
        set { level = newValue }
    }

    func path(in r: CGRect) -> Path {
        var p = Path()
        let top = Double(r.height) * (1 - level)
        let lift = level <= 0.001 ? 0 : height
        p.move(to: CGPoint(x: 0, y: Double(r.height)))
        var x = 0.0
        while x <= Double(r.width) + 6 {
            let y = top + sin(x / 38 + phase) * lift
            p.addLine(to: CGPoint(x: x, y: y))
            x += 6
        }
        p.addLine(to: CGPoint(x: Double(r.width) + 6, y: Double(r.height)))
        p.closeSubpath()
        return p
    }
}

/// Adds one value without a name.
struct QuickMetric: View {
    var metric: Metric
    var day: Day
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var amount = 0.0

    var body: some View {
        let v = store.totals(day)[metric.rawValue], g = store.goal(metric)
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    HStack(spacing: 16) {
                        ZStack {
                            Ring(value: g > 0 ? v / g : 0, color: Color(hex: metric.color), width: 9)
                            Image(systemName: metric.icon).font(.title2).foregroundStyle(Color(hex: metric.color))
                        }
                        .frame(width: 84, height: 84)
                        VStack(alignment: .leading, spacing: 3) {
                            Rolling(text: "\(Fmt.num(v)) \(metric.unit)", value: v).font(.title.weight(.bold))
                            if g > 0 {
                                Text(metric.isLimit ? L("не больше \(Fmt.whole(g)) \(metric.unit)", "no more than \(Fmt.whole(g)) \(metric.unit)") : v >= g ? L("норма \(Fmt.whole(g)) \(metric.unit) набрана", "goal of \(Fmt.whole(g)) \(metric.unit) reached") : L("ещё \(Fmt.whole(g - v)) \(metric.unit) до нормы", "\(Fmt.whole(g - v)) \(metric.unit) to go")).font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    HStack(spacing: 9) {
                        ForEach(metric.quick, id: \.self) { q in Button("+\(Fmt.num(q))") { add(q) }.buttonStyle(MainButton(color: Color(hex: metric.color), filled: false)) }
                    }
                    HStack(spacing: 12) {
                        NumberField(value: $amount, step: metric.quick[0], range: 0...20000, unit: metric.unit, digits: 1)
                        Button(L("Добавить", "Add")) { add(amount); amount = 0 }.buttonStyle(MainButton(color: Color(hex: metric.color))).disabled(amount <= 0)
                    }
                    let list = (store.food[day] ?? []).filter { $0.value(metric) > 0 }
                    if !list.isEmpty {
                        VStack(spacing: 0) {
                            ForEach(list.reversed()) { e in
                                HStack {
                                    Text(e.time).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                                    Text(e.name.isEmpty ? metric.title : e.name).font(.subheadline).lineLimit(1)
                                    Spacer()
                                    Text("+\(Fmt.num(e.value(metric)))").font(.subheadline.weight(.semibold)).monospacedDigit()
                                    Button { Motion.run { store.deleteFood(e, day) } } label: { Image(systemName: "minus.circle.fill").foregroundStyle(.secondary) }.buttonStyle(.plain).accessibilityLabel(L("Удалить", "Delete"))
                                }
                                .padding(.vertical, 9)
                            }
                        }
                        .padding(.horizontal, 14)
                        .background(Color.card, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
                    }
                }
                .padding()
            }
            .page(metric.title, tint: Color(hex: metric.color), inline: true)
            .toolbar { CloseButton() }
            .keyboardDone()
        }
        .sheetStyle([.medium, .large])
    }

    private func add(_ v: Double) {
        guard v > 0 else { return }
        Motion.run { store.addQuick(metric, v, day) }
    }
}

/// Offers to fill in the calories when only protein, fat and carbs are known.
struct EnergyButton: View {
    @Binding var entry: FoodEntry

    var body: some View {
        let k = entry.energy
        if entry.value(.kcal) == 0 && k > 0 {
            Button(L("Посчитать калории: \(Fmt.whole(k))", "Count calories: \(Fmt.whole(k))"), systemImage: "function") { Motion.run { entry.values[Metric.kcal.rawValue] = k } }.font(.subheadline)
        }
    }
}

/// Edits a log entry.
struct EntryEditor: View {
    @State var entry: FoodEntry
    var day: Day
    var isNew: Bool
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(L("Название, можно без него", "Name, optional"), text: $entry.name).font(.body.weight(.medium))
                    TimeField(title: L("Время", "Time"), minutes: Binding(get: { Clock.parse(entry.time) ?? 720 }, set: { entry.time = Clock.text($0) }))
                }
                .rowBackground()
                Section {
                    ForEach(Metric.allCases) { m in
                        NumberField(title: m.title, value: Binding(get: { entry.value(m) }, set: { set(m, $0) }), step: m == .kcal || m == .water ? 50 : 1, range: 0...20000, unit: m.unit, digits: 1)
                    }
                    EnergyButton(entry: $entry)
                }
                .rowBackground()
                if !isNew { Section { Button(L("Удалить запись", "Delete entry"), systemImage: "trash", role: .destructive) { Motion.run { store.deleteFood(entry, day) }; dismiss() } }.rowBackground() }
            }
            .page(isNew ? L("Новая запись", "New entry") : L("Запись", "Entry"), inline: true)
            .toolbar {
                CloseButton()
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("Сохранить", "Save")) { Motion.run { store.updateFood(entry, day) }; Haptic.success(); dismiss() }.disabled(!entry.values.contains { $0 > 0 })
                }
            }
            .keyboardDone()
        }
        .sheetStyle([.medium, .large])
    }

    private func set(_ m: Metric, _ v: Double) {
        while entry.values.count < 7 { entry.values.append(0) }
        entry.values[m.rawValue] = v
    }
}

// MARK: Adding

struct AddFoodView: View {
    enum Mode: String, CaseIterable, Identifiable {
        case find, own, quick
        var id: String { rawValue }
        var title: String {
            switch self {
            case .find: return L("Продукты", "Foods")
            case .own: return L("Мои", "Mine")
            case .quick: return L("Числом", "Numbers")
            }
        }
    }

    var day: Day
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var mode: Mode = .find
    @State private var query = ""
    @State private var item: FoodItem?
    @State private var creating: FoodItem?
    @State private var scanning = false
    @State private var added = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                Segments(items: Mode.allCases, selection: $mode, title: { $0.title }).padding(.horizontal)
                Group {
                    switch mode {
                    case .find: find
                    case .own: own
                    case .quick: QuickEntry(day: day) { done() }
                    }
                }
                .transition(Motion.swap)
            }
            .page(L("Добавить еду", "Add food"), inline: true)
            .toolbar {
                CloseButton()
                ToolbarItem(placement: .topBarTrailing) { Button { scanning = true } label: { Image(systemName: "barcode.viewfinder") }.accessibilityLabel(L("Сканировать штрихкод", "Scan a barcode")) }
                ToolbarItem(placement: .topBarTrailing) { Button { creating = FoodItem(name: query, values: [], custom: true) } label: { Image(systemName: "plus") }.accessibilityLabel(L("Свой продукт", "New food")) }
            }
            .overlay(alignment: .bottom) {
                if added > 0 {
                    Button(L("Готово · добавлено \(added)", "Done · added \(added)")) { dismiss() }.buttonStyle(MainButton(color: .good)).padding().transition(Motion.up)
                }
            }
            .sheet(item: $item) { f in PortionView(item: f, day: day) { done() } }
            .sheet(item: $creating) { f in FoodEditor(item: f) { item = $0 } }
            .sheet(isPresented: $scanning) { ScanSheet { item = $0 } create: { creating = $0 } }
        }
        .sheetStyle()
    }

    private func done() { Motion.run { added += 1 } }

    private var find: some View {
        let list = store.findFoods(query)
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 8) {
                SearchField(text: $query, prompt: L("Творог, курица, банан…", "Cottage cheese, chicken, banana…"))
                if query.isEmpty { recent }
                if list.isEmpty {
                    EmptyState(icon: "magnifyingglass", title: L("Не нашлось", "Not found"), text: L("Создай свой продукт — он останется в списке.", "Create your own food, it stays in the list."), button: L("Создать", "Create")) { creating = FoodItem(name: query, values: [], custom: true) }
                }
                ForEach(list.prefix(query.isEmpty ? 60 : 120)) { f in row(f) }
                Color.clear.frame(height: 90)
            }
            .padding(.horizontal)
            .animation(Motion.snappy, value: query)
        }
        .scrollDismissesKeyboard(.immediately)
    }

    @ViewBuilder
    private var recent: some View {
        let list = store.recentFood()
        if !list.isEmpty {
            SectionTitle(L("Недавнее — добавить как было", "Recent, add as it was"), icon: "clock.arrow.circlepath").padding(.top, 4)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(list) { e in
                        Button {
                            store.addFood(FoodEntry(time: Clock.text(Clock.minutes(of: Date())), name: e.name, values: e.values), day)
                            done()
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(e.name).font(.caption.weight(.semibold)).lineLimit(2, reservesSpace: true).multilineTextAlignment(.leading)
                                Text("\(Fmt.whole(e.value(.kcal))) \(Metric.kcal.unit)").font(.caption2).foregroundStyle(.secondary)
                            }
                            .frame(width: 118, alignment: .leading)
                            .padding(10)
                            .background(Color.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.press)
                    }
                }
                .padding(.horizontal)
            }
            .padding(.horizontal, -16)
            SectionTitle(L("Все продукты", "All foods"), icon: "list.bullet").padding(.top, 6)
        }
    }

    private var own: some View {
        let list = store.foods.filter { $0.favorite || $0.custom }.sorted { ($0.favorite ? 1 : 0, $0.used) > ($1.favorite ? 1 : 0, $1.used) }
        return ScrollView {
            LazyVStack(spacing: 8) {
                if list.isEmpty { EmptyState(icon: "star.fill", title: L("Пока пусто", "Nothing yet"), text: L("Отмечай продукты звёздочкой или создавай свои — они будут здесь.", "Star foods or create your own, they appear here.")) }
                ForEach(list) { f in row(f) }
                Button { creating = FoodItem(name: "", values: [], custom: true) } label: { Label(L("Свой продукт", "New food"), systemImage: "plus") }.buttonStyle(MainButton(filled: false))
                Color.clear.frame(height: 90)
            }
            .padding(.horizontal)
        }
    }

    private func row(_ f: FoodItem) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(f.title).font(.subheadline.weight(.medium)).multilineTextAlignment(.leading)
                Text(facts(f)).font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
            Spacer(minLength: 4)
            Button { Motion.run(Motion.bouncy) { store.toggleFavorite(f) } } label: {
                Image(systemName: f.favorite ? "star.fill" : "star").foregroundStyle(f.favorite ? Color.warn : .secondary).contentTransition(.symbolEffect(.replace)).frame(width: 34, height: 34).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("Избранное", "Favourite"))
        }
        .padding(.leading, 14)
        .padding(.trailing, 8)
        .padding(.vertical, 9)
        .background(Color.card, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture { item = f }
        .accessibilityAddTraits(.isButton)
        .contextMenu {
            Button(L("Изменить", "Edit"), systemImage: "pencil") { creating = f }
            if f.custom && store.foods.contains(where: { $0.id == f.id }) { Button(L("Удалить", "Delete"), systemImage: "trash", role: .destructive) { Motion.run { store.deleteFoodItem(f.id) } } }
        }
    }

    private func facts(_ f: FoodItem) -> String {
        let k = Fmt.whole(f.values[1]), p = Fmt.num(f.values[0]), fat = Fmt.num(f.values[3]), c = Fmt.num(f.values[2])
        return L("\(k) ккал · Б \(p) · Ж \(fat) · У \(c)", "\(k) kcal · P \(p) · F \(fat) · C \(c)")
    }
}

/// Amount of a food with the totals counted at once.
struct PortionView: View {
    var item: FoodItem
    var day: Day
    var added: () -> Void
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var grams = 100.0
    @State private var minutes = Clock.minutes(of: Date())

    var body: some View {
        let v = item.portion(grams)
        let unit = item.isDrink ? L("мл", "ml") : L("г", "g")
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    VStack(spacing: 4) {
                        Text(item.title).font(.title2.weight(.bold)).multilineTextAlignment(.center)
                        Text(L("на 100 \(unit): \(Fmt.whole(item.values[1])) ккал", "per 100 \(unit): \(Fmt.whole(item.values[1])) kcal")).font(.subheadline).foregroundStyle(.secondary)
                    }
                    NumberField(value: $grams, step: 10, range: 0...5000, unit: unit, digits: 1)
                    Flow {
                        if item.serving > 0 && !item.servingTitle.isEmpty { Chip(text: "\(item.servingTitle) · \(Fmt.num(item.serving))", icon: "sf:fork.knife", on: grams == item.serving) { grams = item.serving } }
                        if item.serving > 0 { Chip(text: "× 2", on: grams == item.serving * 2) { grams = item.serving * 2 } }
                        ForEach([50.0, 100, 150, 200, 250, 300], id: \.self) { g in Chip(text: Fmt.num(g), on: grams == g) { grams = g } }
                    }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                        ForEach(Metric.allCases.filter { v[$0.rawValue] > 0 || $0.rawValue < 4 }) { m in
                            VStack(spacing: 2) {
                                Rolling(text: Fmt.num(v[m.rawValue], m == .kcal || m == .water ? 0 : 1), value: v[m.rawValue]).font(.headline).foregroundStyle(Color(hex: m.color))
                                Text("\(m.title), \(m.unit)").font(.caption2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(Color.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                    }
                    TimeField(title: L("Время", "Time"), minutes: $minutes)
                    Button(L("Добавить", "Add")) {
                        store.addFood(item, grams: grams, day, time: Clock.text(minutes))
                        added()
                        dismiss()
                    }
                    .buttonStyle(MainButton())
                    .disabled(grams <= 0)
                }
                .padding()
            }
            .page("", inline: true)
            .toolbar { CloseButton() }
            .keyboardDone()
        }
        .sheetStyle([.large])
        .onAppear { grams = item.serving > 0 ? item.serving : 100 }
    }
}

/// Values by hand, for a meal that is not in the table.
struct QuickEntry: View {
    var day: Day
    var added: () -> Void
    @Environment(Store.self) private var store
    @State private var entry = FoodEntry(time: Clock.text(Clock.minutes(of: Date())), name: "", values: Array(repeating: 0, count: 7))

    var body: some View {
        let shown = Metric.allCases.filter { store.tracked.contains($0) || $0.rawValue < 4 }
        ScrollView {
            VStack(spacing: 14) {
                TextField(L("Название, можно без него", "Name, optional"), text: $entry.name).padding(13).background(Color.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                Card {
                    VStack(spacing: 11) {
                        ForEach(shown) { m in
                            NumberField(title: m.title, value: Binding(get: { entry.value(m) }, set: { entry.values[m.rawValue] = $0 }), step: m.quick[0], range: 0...20000, unit: m.unit, digits: 1)
                        }
                        EnergyButton(entry: $entry)
                        TimeField(title: L("Время", "Time"), minutes: Binding(get: { Clock.parse(entry.time) ?? 720 }, set: { entry.time = Clock.text($0) }))
                    }
                }
                Button(L("Добавить", "Add")) {
                    store.addFood(entry, day)
                    entry = FoodEntry(time: Clock.text(Clock.minutes(of: Date())), name: "", values: Array(repeating: 0, count: 7))
                    added()
                }
                .buttonStyle(MainButton())
                .disabled(!entry.values.contains { $0 > 0 })
                Color.clear.frame(height: 90)
            }
            .padding(.horizontal)
        }
        .keyboardDone()
    }
}

/// A food of the user, or a corrected copy of a built-in one.
struct FoodEditor: View {
    @State var item: FoodItem
    var saved: (FoodItem) -> Void
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section { TextField(L("Название", "Name"), text: $item.name).font(.title3.weight(.semibold)) }.rowBackground()
                Section(L("На 100 г или 100 мл", "Per 100 g or 100 ml")) {
                    ForEach(Metric.allCases) { m in
                        NumberField(title: m.title, value: Binding(get: { item.values[m.rawValue] }, set: { item.values[m.rawValue] = $0 }), step: m == .kcal || m == .water ? 10 : 1, range: 0...1000, unit: m.unit, digits: 1)
                    }
                    let count = item.values[0] * 4 + item.values[2] * 4 + item.values[3] * 9
                    if item.values[1] == 0 && count > 0 { Button(L("Посчитать калории: \(Fmt.whole(count))", "Count calories: \(Fmt.whole(count))")) { item.values[1] = count.rounded() } }
                }
                .rowBackground()
                Section(L("Обычная порция", "Usual serving")) {
                    TextField(L("Например: стакан, штука, тарелка", "For example: glass, piece, plate"), text: $item.servingName)
                    NumberField(title: L("Вес порции", "Serving weight"), value: $item.serving, step: 10, range: 1...3000, unit: L("г", "g"), digits: 0)
                }
                .rowBackground()
                if let code = item.barcode { Section(L("Штрихкод", "Barcode")) { Text(code).monospacedDigit().foregroundStyle(.secondary) }.rowBackground() }
            }
            .page(L("Свой продукт", "My food"), inline: true)
            .toolbar {
                CloseButton()
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("Сохранить", "Save")) {
                        var n = item
                        n.name = n.name.trimmingCharacters(in: .whitespaces)
                        n.custom = true
                        n.english = ""
                        store.saveFoodItem(n)
                        Haptic.success()
                        dismiss()
                        let done = n
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { saved(done) }
                    }
                    .disabled(item.name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .keyboardDone()
        }
        .sheetStyle()
    }
}
