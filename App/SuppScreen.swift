import SwiftUI

/// Icon names shared with the computer and the symbols that draw them here.
enum SuppIcon {
    static let map: [String: String] = [
        "capsule": "pill.fill", "pill": "pills.fill", "jar": "cylinder.fill", "shaker": "waterbottle.fill", "drop": "drop.fill", "fish": "fish.fill",
        "sun": "sun.max.fill", "bolt": "bolt.fill", "leaf": "leaf.fill", "heart": "heart.fill", "moon": "moon.fill", "shield": "shield.fill",
        "bone": "figure.stand", "citrus": "carrot.fill", "flask": "flask.fill", "star": "star.fill", "dumbbell": "dumbbell.fill", "glass": "mug.fill",
    ]

    /// A name from a newer version of the computer app becomes a star.
    static func id(_ icon: String) -> String {
        if let symbol = map[icon] { return "sf:" + symbol }
        return icon.contains(":") || icon.unicodeScalars.contains { $0.value > 127 } ? icon : "sf:star.fill"
    }

    /// Keeps the shared name when the symbol has one, so the computer shows the same picture.
    static func shared(_ id: String) -> String {
        guard id.hasPrefix("sf:") else { return id }
        let name = String(id.dropFirst(3))
        return map.first { $0.value == name }?.key ?? id
    }
}

extension Supplement {
    var iconId: String { SuppIcon.id(icon) }
    func amount(_ dose: Double) -> String { "\(Fmt.num(dose)) \(Supplement.unitTitle(unit, dose))" }

    var schedule: String {
        var parts: [String] = []
        switch days {
        case "training": parts.append(L("в дни тренировок", "training days"))
        case "rest": parts.append(L("в дни отдыха", "rest days"))
        case "custom": parts.append(Names.mask(mask))
        default: parts.append(L("каждый день", "every day"))
        }
        let often = times.count > 1 ? countText(times.count, "раз", "раза", "раз", "time", "times") + L(" в любое время", " at any time") : L("в любое время", "any time")
        parts.append(anyTime ? often : times.joined(separator: ", "))
        return parts.joined(separator: ", ")
    }
}

struct SupplementsScreen: View {
    enum Mode: String, CaseIterable, Identifiable {
        case day, own, catalog
        var id: String { rawValue }
        var title: String {
            switch self {
            case .day: return L("Приём", "Intake")
            case .own: return L("Мои", "Mine")
            case .catalog: return L("Каталог", "Catalog")
            }
        }
        var icon: String {
            switch self {
            case .day: return "checklist"
            case .own: return "pills.fill"
            case .catalog: return "square.grid.2x2.fill"
            }
        }
    }

    @Environment(Store.self) private var store
    @State private var mode: Mode = .day
    @State private var day = Day.today
    @State private var editing: Supplement?
    @State private var open: Supplement?

    var body: some View {
        NavigationStack {
            VStack(spacing: 8) {
                Segments(items: Mode.allCases, selection: $mode, title: { $0.title }, icon: { $0.icon }).padding(.horizontal)
                Group {
                    switch mode {
                    case .day: SuppDay(day: $day, open: { open = $0 }, add: { Motion.run { mode = .catalog } })
                    case .own: SuppOwn(open: { open = $0 }, edit: { editing = $0 }, add: { Motion.run { mode = .catalog } })
                    case .catalog: SuppCatalog { editing = $0 }
                    }
                }
                .transition(Motion.swap)
            }
            .page(L("Добавки", "Supplements"), inline: true)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button { editing = Supplement(name: "") } label: { Image(systemName: "plus") }.accessibilityLabel(L("Своя добавка", "New supplement")) }
                SettingsButton()
            }
            .sheet(item: $editing) { SuppEditor(item: $0) }
            .sheet(item: $open) { SuppDetail(id: $0.id) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .tabTapped)) { note in
            if note.object as? String == TabID.supps.rawValue { Motion.run { mode = .day; day = store.today } }
        }
        .onChange(of: store.today) { old, new in if day == old { day = new } }
    }
}

// MARK: Day

struct SuppDay: View {
    @Binding var day: Day
    var open: (Supplement) -> Void
    var add: () -> Void
    @Environment(Store.self) private var store

    private struct Intake: Identifiable {
        var item: Supplement
        var index: Int
        var time: String
        var plan: SuppPlan
        var id: String { "\(item.id)|\(index)" }
    }

    private struct Slot: Identifiable {
        var id: String
        var items: [Intake]
    }

    var body: some View {
        let slots = make()
        let p = store.suppProgress(day)
        ScrollView {
            VStack(spacing: 14) {
                WeekStrip(day: $day, progress: { d in
                    let p = store.suppProgress(d)
                    return p.total == 0 ? nil : Double(p.done) / Double(p.total)
                })
                if store.supplements.isEmpty {
                    EmptyState(icon: "pills.fill", title: L("Добавок пока нет", "No supplements yet"), text: L("Выбери готовые из каталога или создай свою — напомню вовремя и посчитаю остаток.", "Pick some from the catalog or create your own. You get reminders and the amount left."), button: L("Открыть каталог", "Open the catalog"), action: add)
                } else {
                    VStack(spacing: 14) {
                        header(p)
                        ForEach(slots) { s in slot(s) }
                        if slots.isEmpty { Text(L("На этот день ничего не запланировано.", "Nothing is planned for this day.")).font(.subheadline).foregroundStyle(.secondary).padding(.vertical, 20) }
                        idle
                    }
                    .swipeDays($day)
                    SuppYear { d in Motion.run { day = d } }
                }
                Color.clear.frame(height: TabBar.height + 24)
            }
            .padding(.horizontal)
            .animation(Motion.spring, value: slots.map(\.id))
        }
    }

    private func make() -> [Slot] {
        var map: [String: [Intake]] = [:]
        for s in store.supplements {
            let p = store.plan(s, day)
            guard p.scheduled else { continue }
            for (i, t) in p.times.enumerated() { map[s.anyTime ? "" : t, default: []].append(Intake(item: s, index: i, time: t, plan: p)) }
        }
        // The group without a time comes last.
        return map.keys.sorted { ($0.isEmpty ? 1 : 0, $0) < ($1.isEmpty ? 1 : 0, $1) }.map { Slot(id: $0, items: map[$0] ?? []) }
    }

    private func header(_ p: (done: Int, total: Int)) -> some View {
        Card {
            HStack(spacing: 16) {
                ZStack {
                    Ring(value: p.total == 0 ? 0 : Double(p.done) / Double(p.total), color: p.total > 0 && p.done == p.total ? .good : .accent, width: 9)
                    if p.total > 0 && p.done == p.total { Image(systemName: "checkmark").font(.title2.weight(.heavy)).foregroundStyle(Color.good).transition(Motion.pop) } else { Text("\(p.done)/\(p.total)").font(.headline).monospacedDigit().contentTransition(.numericText()) }
                }
                .frame(width: 74, height: 74)
                VStack(alignment: .leading, spacing: 4) {
                    Text(Names.relative(day, today: store.today)).font(.title3.weight(.bold))
                    Text(p.total == 0 ? L("Приёмов нет", "No intakes") : p.done == p.total ? L("Всё принято", "All taken") : L("Осталось \(p.total - p.done)", "\(p.total - p.done) left")).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if p.done < p.total && day <= store.today {
                    Button(L("Принял всё", "Take all")) { Motion.run { store.takeAll(day) } }.font(.subheadline.weight(.semibold)).padding(.horizontal, 13).padding(.vertical, 9).background(Color.accent.opacity(0.15), in: Capsule()).buttonStyle(.press)
                }
            }
        }
    }

    private func slot(_ s: Slot) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(s.id.isEmpty ? L("В любое время", "Any time") : s.id, icon: s.id.isEmpty ? "infinity" : "clock.fill") {
                if day == store.today, late(s) { Text(L("пора", "now")).font(.caption.weight(.bold)).foregroundStyle(Color.warn) }
            }
            VStack(spacing: 8) { ForEach(s.items) { row($0) } }
        }
        .transition(Motion.pop)
    }

    private func late(_ s: Slot) -> Bool {
        guard let t = Clock.parse(s.id), t <= Clock.minutes(of: Date()) else { return false }
        return s.items.contains { !store.taken($0.item, day).contains($0.index) }
    }

    private func row(_ i: Intake) -> some View {
        let s = i.item, on = store.taken(s, day).contains(i.index)
        return HStack(spacing: 12) {
            IconBadge(icon: s.iconId, color: s.color, size: 42)
            VStack(alignment: .leading, spacing: 2) {
                Text(s.name).font(.subheadline.weight(.semibold)).strikethrough(on, color: .secondary).foregroundStyle(on ? .secondary : .primary)
                HStack(spacing: 6) {
                    Text(s.amount(i.plan.dose)).font(.caption.weight(.semibold)).foregroundStyle(i.plan.loading ? Color.warn : .secondary)
                    if s.anyTime && i.plan.times.count > 1 { Text(L("приём \(i.index + 1) из \(i.plan.times.count)", "intake \(i.index + 1) of \(i.plan.times.count)")).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                    if !i.plan.info.isEmpty { Text(i.plan.info).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                }
            }
            Spacer(minLength: 4)
            Button { open(s) } label: { Image(systemName: "info.circle").foregroundStyle(.tertiary).padding(6) }.buttonStyle(.plain).accessibilityLabel(L("Подробнее", "Details"))
            CheckCircle(done: on, color: Color(hex: s.color), size: 32)
        }
        .padding(12)
        .background(Color.card, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(Color.line, lineWidth: 1))
        .contentShape(Rectangle())
        .onTapGesture { Motion.run { store.toggleIntake(s, i.index, day) } }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    /// What is not taken today and why.
    @ViewBuilder
    private var idle: some View {
        let list = store.supplements.filter { !store.plan($0, day).scheduled }
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(day == store.today ? L("Сегодня не нужно", "Not today") : L("В этот день не нужно", "Not on this day"), icon: "moon.zzz.fill")
                ForEach(list) { s in
                    Button { open(s) } label: {
                        HStack(spacing: 11) {
                            IconBadge(icon: s.iconId, color: s.color, size: 32).saturation(0.3)
                            Text(s.name).font(.subheadline).foregroundStyle(.secondary)
                            Spacer()
                            Text(store.plan(s, day).info).font(.caption).foregroundStyle(.tertiary).multilineTextAlignment(.trailing)
                        }
                        .padding(.horizontal, 4)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.press)
                }
            }
            .padding(.top, 4)
        }
    }
}

/// A year of all supplements: bright days are complete.
struct SuppYear: View {
    var open: (Day) -> Void
    @Environment(Store.self) private var store
    @State private var shares: [Int: Double] = [:]

    var body: some View {
        let full = shares.values.filter { $0 >= 1 }.count
        Card {
            VStack(alignment: .leading, spacing: 11) {
                SectionTitle(L("Год", "Year"), icon: "calendar") {
                    Text(L("всё принято: \(countText(full, "день", "дня", "дней", "day", "days"))", "all taken: \(countText(full, "день", "дня", "дней", "day", "days"))")).font(.caption).foregroundStyle(.secondary)
                }
                HeatMap(from: store.today - 364, to: store.today, color: .good, value: { shares[$0.ordinal] }, tap: open)
                Text(L("Яркий день — принято всё, бледный — часть. Нажми на день, чтобы открыть его.", "Bright days are complete, pale ones are not. Tap a day to open it.")).font(.caption2).foregroundStyle(.secondary)
            }
        }
        .onChange(of: store.suppTaken, initial: true) { _, _ in count() }
        .onChange(of: store.supplements) { _, _ in count() }
    }

    private func count() {
        var out: [Int: Double] = [:]
        for d in store.suppTaken.keys where d > store.today - 365 && d <= store.today {
            let p = store.suppProgress(d)
            if p.done > 0 { out[d.ordinal] = Double(p.done) / Double(max(1, p.total)) }
        }
        shares = out
    }
}

// MARK: Own list

struct SuppOwn: View {
    var open: (Supplement) -> Void
    var edit: (Supplement) -> Void
    var add: () -> Void
    @Environment(Store.self) private var store

    var body: some View {
        if store.supplements.isEmpty {
            ScrollView { EmptyState(icon: "pills.fill", title: L("Добавок пока нет", "No supplements yet"), text: L("Начни с каталога.", "Start with the catalog."), button: L("Открыть каталог", "Open the catalog"), action: add).padding() }
        } else {
            List {
                Section {
                    ForEach(store.supplements) { s in
                        Button { open(s) } label: { row(s) }
                            .buttonStyle(.plain)
                            .swipeActions(edge: .trailing) {
                                Button(L("Изменить", "Edit"), systemImage: "pencil") { edit(s) }.tint(.accent)
                                Button(s.active ? L("Пауза", "Pause") : L("Включить", "Resume"), systemImage: s.active ? "pause.fill" : "play.fill") { pause(s) }.tint(.warn)
                            }
                    }
                    .onMove { store.moveSupplements(from: $0, to: $1) }
                } footer: { Text(L("Удерживай и тяни, чтобы поменять порядок. Смахни влево, чтобы изменить или поставить на паузу.", "Hold and drag to reorder. Swipe left to edit or pause.")) }
                .rowBackground()
                Color.clear.frame(height: TabBar.height).listRowBackground(Color.clear)
            }
            .scrollContentBackground(.hidden)
        }
    }

    private func pause(_ s: Supplement) {
        var n = s
        n.active.toggle()
        Haptic.firm()
        Motion.run { store.saveSupplement(n) }
    }

    private func row(_ s: Supplement) -> some View {
        HStack(spacing: 12) {
            IconBadge(icon: s.iconId, color: s.color, size: 40)
            VStack(alignment: .leading, spacing: 3) {
                Text(s.name).font(.subheadline.weight(.semibold))
                Text("\(s.amount(s.dose)), \(s.schedule)").font(.caption).foregroundStyle(.secondary).lineLimit(2)
                if let n = store.daysLeft(s) {
                    Label(n >= 365 ? L("хватит надолго", "lasts long") : L("хватит на \(countText(n, "день", "дня", "дней", "day", "days"))", "lasts \(countText(n, "день", "дня", "дней", "day", "days"))"), systemImage: "shippingbox.fill")
                        .labelStyle(TightLabel()).font(.caption2.weight(.medium)).foregroundStyle(n < 7 ? Color.warn : .secondary)
                }
            }
            Spacer(minLength: 0)
            if !s.active { Image(systemName: "pause.circle.fill").foregroundStyle(Color.warn) }
        }
        .opacity(s.active ? 1 : 0.55)
        .contentShape(Rectangle())
    }
}

// MARK: Catalog

struct SuppCatalog: View {
    var pick: (Supplement) -> Void
    @Environment(Store.self) private var store
    @State private var query = ""

    var body: some View {
        let own = Set(store.supplements.map { $0.name.lowercased() })
        let list = SuppPreset.all.filter { query.isEmpty || ($0.item.name + $0.hint).lowercased().contains(query.lowercased()) }
        ScrollView {
            LazyVStack(spacing: 10) {
                SearchField(text: $query, prompt: L("Креатин, магний, протеин…", "Creatine, magnesium, protein…"))
                ForEach(list) { p in
                    let has = own.contains(p.item.name.lowercased())
                    Button { pick(fresh(p.item)) } label: {
                        HStack(alignment: .top, spacing: 13) {
                            IconBadge(icon: p.item.iconId, color: p.item.color, size: 46)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(p.item.name).font(.headline)
                                Text("\(p.item.amount(p.item.dose)), \(p.item.schedule)").font(.caption.weight(.medium)).foregroundStyle(.accent)
                                Text(p.hint).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: has ? "checkmark.circle.fill" : "plus.circle.fill").font(.title2).foregroundStyle(has ? Color.good : .accent)
                        }
                        .padding(13)
                        .background(Color.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.line, lineWidth: 1))
                    }
                    .buttonStyle(.press)
                }
                Text(L("Это общие сведения, а не назначение врача. При болезнях, беременности и приёме лекарств посоветуйся с врачом.", "General information, not medical advice. Talk to a doctor if you are ill, pregnant or take medicine.")).font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.top, 6)
                Color.clear.frame(height: TabBar.height + 24)
            }
            .padding(.horizontal)
        }
        .scrollDismissesKeyboard(.immediately)
    }

    private func fresh(_ s: Supplement) -> Supplement {
        var n = s
        n.id = Ids.new()
        n.start = store.today
        return n
    }
}

// MARK: Detail

struct SuppDetail: View {
    var id: String
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var editing: Supplement?
    @State private var removing = false

    var body: some View {
        NavigationStack {
            ScrollView {
                if let s = store.supplements.first(where: { $0.id == id }) {
                    VStack(spacing: 14) {
                        head(s)
                        tiles(s)
                        pack(s)
                        year(s)
                        if !s.note.isEmpty { Card { Label(s.note, systemImage: "note.text").font(.subheadline).frame(maxWidth: .infinity, alignment: .leading) } }
                        if s.hasNutrition { nutrition(s) }
                        HStack(spacing: 10) {
                            Button { toggle(s) } label: { Label(s.active ? L("Пауза", "Pause") : L("Включить", "Resume"), systemImage: s.active ? "pause.fill" : "play.fill") }.buttonStyle(MainButton(color: .warn, filled: false))
                            Button(role: .destructive) { removing = true } label: { Label(L("Удалить", "Delete"), systemImage: "trash") }.buttonStyle(MainButton(color: .bad, filled: false))
                        }
                    }
                    .padding()
                }
            }
            .page("", inline: true)
            .toolbar {
                CloseButton()
                ToolbarItem(placement: .confirmationAction) { Button(L("Изменить", "Edit")) { editing = store.supplements.first { $0.id == id } } }
            }
            .sheet(item: $editing) { SuppEditor(item: $0) }
            .confirmationDialog(L("Удалить добавку? Прошлые отметки останутся.", "Delete the supplement? Past marks stay."), isPresented: $removing, titleVisibility: .visible) {
                Button(L("Удалить", "Delete"), role: .destructive) { Motion.run { store.deleteSupplement(id) }; dismiss() }
            }
        }
        .sheetStyle()
    }

    private func toggle(_ s: Supplement) {
        var n = s
        n.active.toggle()
        Haptic.firm()
        Motion.run { store.saveSupplement(n) }
    }

    private func head(_ s: Supplement) -> some View {
        let p = store.plan(s, store.today)
        return VStack(spacing: 8) {
            IconBadge(icon: s.iconId, color: s.color, size: 82)
            Text(s.name).font(.title.weight(.bold)).multilineTextAlignment(.center)
            Text("\(s.amount(p.loading ? p.dose : s.dose)), \(s.schedule)").font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            if !p.info.isEmpty { Text(p.info).font(.footnote.weight(.semibold)).padding(.horizontal, 13).padding(.vertical, 7).background(Color(hex: s.color).opacity(0.18), in: Capsule()) }
        }
    }

    /// Share of taken intakes in the last days and the current streak.
    private func adherence(_ s: Supplement, _ days: Int) -> (done: Int, total: Int, streak: Int) {
        var done = 0, total = 0, streak = 0, running = true
        for i in 0..<days {
            let d = store.today - i
            guard d >= s.start else { break }
            let p = store.plan(s, d)
            guard p.scheduled else { continue }
            let n = min(p.times.count, store.taken(s, d).count)
            // Today is not over yet.
            if i == 0 && n < p.times.count { continue }
            done += n
            total += p.times.count
            if n >= p.times.count { if running { streak += 1 } } else { running = false }
        }
        return (done, total, streak)
    }

    private func tiles(_ s: Supplement) -> some View {
        let a = adherence(s, 30), long = adherence(s, 365)
        return Tiles {
            StatTile(title: L("За 30 дней", "In 30 days"), value: a.total == 0 ? "—" : "\(a.done * 100 / a.total)%", icon: "chart.pie.fill", color: Color(hex: s.color), note: a.total == 0 ? "" : L("\(a.done) из \(a.total) приёмов", "\(a.done) of \(a.total) intakes"))
            StatTile(title: L("Дней без пропуска", "Days without a miss"), value: "\(long.streak)", icon: "flame.fill", color: .warn)
        }
    }

    private func pack(_ s: Supplement) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                Toggle(isOn: Binding(get: { store.stock[s.id] != nil }, set: { on in Motion.run { store.setStock(s.id, on ? s.dose * 30 : nil) } })) {
                    Label(L("Следить за остатком", "Track what is left"), systemImage: "shippingbox.fill").font(.headline)
                }
                if let left = store.stock[s.id] {
                    NumberField(title: L("Осталось", "Left"), value: Binding(get: { left }, set: { store.setStock(s.id, $0) }), step: s.dose, range: 0...100000, unit: Supplement.unitTitle(s.unit), digits: 1)
                    if let n = store.daysLeft(s) {
                        Text(n >= 365 ? L("Хватит больше чем на год.", "Enough for more than a year.") : L("Хватит на \(countText(n, "день", "дня", "дней", "day", "days")) — до \(Names.dayMonth(store.today + n)).", "Enough for \(countText(n, "день", "дня", "дней", "day", "days")), until \(Names.dayMonth(store.today + n))."))
                            .font(.subheadline).foregroundStyle(n < 7 ? Color.warn : .secondary)
                    }
                }
            }
        }
    }

    private func year(_ s: Supplement) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 11) {
                SectionTitle(L("Год", "Year"), icon: "calendar")
                HeatMap(from: store.today - 364, to: store.today, color: Color(hex: s.color)) { d in
                    let n = store.taken(s, d).count
                    if n > 0 { return Double(n) / Double(max(1, store.plan(s, d).times.count)) }
                    return d >= s.start && store.plan(s, d).scheduled ? 0 : nil
                }
            }
        }
    }

    private func nutrition(_ s: Supplement) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 9) {
                SectionTitle(L("Один приём добавляет в питание", "One intake adds to nutrition"), icon: "fork.knife")
                Flow(spacing: 7) {
                    ForEach(Metric.allCases.filter { s.nutr[$0.rawValue] > 0 }) { m in
                        Text("\(m.title) \(Fmt.num(s.nutr[m.rawValue])) \(m.unit)").font(.caption.weight(.medium)).padding(.horizontal, 10).padding(.vertical, 6).background(Color(hex: m.color).opacity(0.17), in: Capsule())
                    }
                }
            }
        }
    }
}

// MARK: Editor

struct SuppEditor: View {
    @State var item: Supplement
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var course = false
    @State private var loading = false
    @State private var food = false

    var body: some View {
        NavigationStack {
            Form {
                name
                when
                days
                courses
                extra
            }
            .page(isNew ? L("Новая добавка", "New supplement") : L("Добавка", "Supplement"), tint: Color(hex: item.color), inline: true)
            .toolbar {
                CloseButton()
                ToolbarItem(placement: .confirmationAction) { Button(L("Сохранить", "Save")) { save() }.disabled(item.name.trimmingCharacters(in: .whitespaces).isEmpty || item.days == "custom" && item.mask == 0) }
            }
            .keyboardDone()
            .animation(Motion.spring, value: item.mode)
            .animation(Motion.spring, value: item.times)
            .animation(Motion.spring, value: item.days)
        }
        .sheetStyle()
        .onAppear {
            course = item.courseWeeks > 0
            loading = item.loadDays > 0
            food = item.hasNutrition
        }
    }

    private var isNew: Bool { !store.supplements.contains { $0.id == item.id } }

    private var name: some View {
        Section {
            HStack(spacing: 14) {
                IconButton(icon: Binding(get: { item.iconId }, set: { item.icon = SuppIcon.shared($0) }), color: $item.color)
                TextField(L("Название", "Name"), text: $item.name).font(.title3.weight(.semibold))
            }
            NumberField(title: L("Доза", "Dose"), value: $item.dose, step: item.dose >= 100 ? 50 : item.dose >= 10 ? 5 : 0.5, range: 0.01...100000, digits: 2)
            Picker(L("Единица", "Unit"), selection: $item.unit) { ForEach(units, id: \.self) { Text(Supplement.unitTitle($0)).tag($0) } }
        }
        .rowBackground()
    }

    private var units: [String] { Supplement.units.contains(item.unit) ? Supplement.units : Supplement.units + [item.unit] }

    private var when: some View {
        Section {
            Picker(L("Когда", "When"), selection: $item.mode) {
                Text(L("По времени", "At set times")).tag("time")
                Text(L("В любое время", "Any time")).tag("day")
            }
            .pickerStyle(.segmented)
            if item.anyTime {
                Stepper(value: Binding(get: { item.times.count }, set: { item.times = Supplement.defaultTimes($0) }), in: 1...6) { row(L("Раз в день", "Times a day"), "\(item.times.count)") }
                Toggle(L("Напомнить, если не отмечено", "Remind when not ticked"), isOn: $item.remind)
                if item.remind { TimeField(title: L("Время напоминания", "Reminder time"), minutes: time($item.remindAt, 1200)) }
            } else {
                ForEach(item.times.indices, id: \.self) { i in
                    HStack {
                        TimeField(title: item.times.count == 1 ? L("Приём", "Intake") : L("Приём \(i + 1)", "Intake \(i + 1)"), minutes: slot(i))
                        if item.times.count > 1 { Button { remove(i) } label: { Image(systemName: "minus.circle.fill").foregroundStyle(Color.bad) }.buttonStyle(.borderless).accessibilityLabel(L("Удалить", "Delete")) }
                    }
                }
                if item.times.count < 6 { Button(L("Добавить приём", "Add an intake"), systemImage: "plus") { item.times = (item.times + [next]).sorted() } }
                Toggle(L("Напоминать", "Remind"), isOn: $item.remind)
            }
        }
        .rowBackground()
    }

    private var next: String {
        let last = item.times.last.flatMap(Clock.parse) ?? 480
        return Clock.text(min(23 * 60, last + 240))
    }

    private func remove(_ i: Int) { if item.times.indices.contains(i) { item.times.remove(at: i) } }

    private func slot(_ i: Int) -> Binding<Int> {
        Binding(get: { item.times.indices.contains(i) ? Clock.parse(item.times[i]) ?? 540 : 540 }, set: { if item.times.indices.contains(i) { item.times[i] = Clock.text($0) } })
    }

    private func time(_ text: Binding<String>, _ fallback: Int) -> Binding<Int> {
        Binding(get: { Clock.parse(text.wrappedValue) ?? fallback }, set: { text.wrappedValue = Clock.text($0) })
    }

    private var days: some View {
        Section(L("Дни", "Days")) {
            Picker(L("Принимать", "Take"), selection: $item.days) {
                Text(L("Каждый день", "Every day")).tag("all")
                Text(L("В дни тренировок", "Training days")).tag("training")
                Text(L("В дни отдыха", "Rest days")).tag("rest")
                Text(L("По дням недели", "On weekdays")).tag("custom")
            }
            if item.days == "custom" { WeekdayPicker(mask: $item.mask, color: Color(hex: item.color)) }
            DatePicker(L("Начало", "Start"), selection: $item.start.date, displayedComponents: .date)
        }
        .rowBackground()
    }

    private var courses: some View {
        Section {
            Toggle(L("Курсом, с перерывом", "In courses with a break"), isOn: $course.animation(Motion.spring))
            if course {
                Stepper(value: $item.courseWeeks, in: 1...52) { row(L("Пить", "Take"), weeks(item.courseWeeks)) }
                Stepper(value: $item.breakWeeks, in: 0...52) { row(L("Перерыв", "Break"), item.breakWeeks == 0 ? L("один курс и всё", "one course only") : weeks(item.breakWeeks)) }
            }
            Toggle(L("Загрузка в начале", "Loading phase"), isOn: $loading.animation(Motion.spring))
            if loading {
                Stepper(value: $item.loadDays, in: 1...30) { row(L("Дней", "Days"), "\(item.loadDays)") }
                NumberField(title: L("Доза за приём", "Dose per intake"), value: $item.loadDose, step: item.dose >= 10 ? 5 : 1, range: 0...100000, unit: Supplement.unitTitle(item.unit), digits: 2)
                Stepper(value: $item.loadTimes, in: 1...6) { row(L("Приёмов в день", "Intakes a day"), "\(item.loadTimes)") }
            }
        } header: { Text(L("Курс", "Course")) }
        .rowBackground()
        .onChange(of: course) { _, on in if on { if item.courseWeeks == 0 { item.courseWeeks = 8; item.breakWeeks = 4 } } }
        .onChange(of: loading) { _, on in
            guard on else { return }
            if item.loadDays == 0 { item.loadDays = 7 }
            if item.loadDose <= 0 { item.loadDose = item.dose }
            if item.loadTimes == 0 { item.loadTimes = 4 }
        }
    }

    private func weeks(_ n: Int) -> String { countText(n, "неделя", "недели", "недель", "week", "weeks") }
    private func row(_ title: String, _ value: String) -> some View { LabeledContent(title) { Text(value).monospacedDigit().contentTransition(.numericText()) } }

    private var extra: some View {
        Group {
            Section {
                Toggle(L("Считать в питании", "Count in nutrition"), isOn: $food.animation(Motion.spring))
                if food {
                    ForEach(Metric.allCases) { m in
                        NumberField(title: m.title, value: Binding(get: { item.nutr[m.rawValue] }, set: { item.nutr[m.rawValue] = $0 }), step: m == .kcal || m == .water ? 10 : 1, range: 0...5000, unit: m.unit, digits: 1)
                    }
                }
            } footer: { if food { Text(L("Цифры на один приём, с этикетки.", "Numbers for one intake, from the label.")) } }
            .rowBackground()
            Section(L("Заметка", "Note")) { TextField(L("С едой, не с кофе…", "With food, not with coffee…"), text: $item.note, axis: .vertical).lineLimit(1...4) }.rowBackground()
        }
    }

    private func save() {
        var s = item
        s.name = s.name.trimmingCharacters(in: .whitespaces)
        if !course { s.courseWeeks = 0; s.breakWeeks = 0 }
        if !loading { s.loadDays = 0 }
        if !food { s.nutr = Array(repeating: 0, count: 7) }
        s.times = Array(Set(s.times)).sorted()
        if s.times.isEmpty { s.times = ["09:00"] }
        let first = store.supplements.isEmpty
        Motion.run { store.saveSupplement(s) }
        if s.remind && Notifier.shared.allowed == nil { Notifier.shared.ask() }
        Haptic.success()
        if first { Snack.shared.show(L("Добавка в плане", "Added to the plan"), icon: "pills.fill") }
        dismiss()
    }
}
