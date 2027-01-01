import Charts
import SwiftUI

/// Icons of own exercises are kept as `sym:<name>:<#colour>` or as a picture inside the row,
/// `img:<PNG in base64>`. The computer reads both. A symbol it does not know is added behind the colour.
enum ExerciseIcon {
    static let names: [String: String] = [
        "dumbbell": "dumbbell.fill", "strength": "figure.strengthtraining.traditional", "arm": "figure.arms.open", "leg": "figure.step.training",
        "run": "figure.run", "bike": "figure.outdoor.cycle", "swim": "figure.pool.swim", "yoga": "figure.yoga", "core": "figure.core.training",
        "box": "figure.boxing", "climb": "figure.climbing", "heart": "heart.fill", "flame": "flame.fill", "bolt": "bolt.fill", "target": "target", "star": "star.fill",
    ]

    static func parse(_ raw: String) -> (icon: String, color: String)? {
        let p = raw.components(separatedBy: ":")
        guard p.count >= 3, p[0] == "sym" else { return nil }
        if p.count > 3 { return (p[3...].joined(separator: ":"), p[2]) }
        return ("sf:" + (names[p[1]] ?? "dumbbell.fill"), p[2])
    }

    static func make(icon: String, color: String) -> String {
        if icon.hasPrefix("img:"), let picture = IconFiles.embedded(icon) { return picture }
        let symbol = icon.hasPrefix("sf:") ? String(icon.dropFirst(3)) : ""
        if let known = names.first(where: { $0.value == symbol }) { return "sym:\(known.key):\(color)" }
        return "sym:dumbbell:\(color):\(icon)"
    }

    /// Symbols for the cardio machines, found by the name.
    static let cardio: [(word: String, symbol: String)] = [
        ("вело", "figure.indoor.cycle"), ("эллип", "figure.elliptical"), ("греб", "figure.rower"), ("плав", "figure.pool.swim"), ("ходьб", "figure.walk"),
        ("лестн", "figure.stair.stepper"), ("степ", "figure.stair.stepper"), ("скакал", "figure.jumprope"), ("канат", "figure.mixed.cardio"),
    ]
}

extension LibraryExercise {
    var iconId: String {
        if let own = ExerciseIcon.parse(icon) { return own.icon }
        if icon.hasPrefix("img:") { return icon }
        let symbol: String
        switch isCustom ? kind : pattern {
        case "hpush": symbol = "figure.strengthtraining.traditional"
        case "vpush": symbol = "figure.arms.open"
        case "hpull": symbol = "figure.rower"
        case "vpull": symbol = "figure.climbing"
        case "squat": symbol = "figure.strengthtraining.functional"
        case "hinge": symbol = "figure.cross.training"
        case "lunge": symbol = "figure.step.training"
        case "carry": symbol = "figure.walk.motion"
        case "core": symbol = "figure.core.training"
        case "cardio":
            let n = name.lowercased()
            symbol = ExerciseIcon.cardio.first { n.contains($0.word) }?.symbol ?? "figure.run"
        default: symbol = "dumbbell.fill"
        }
        return "sf:" + symbol
    }

    var iconColor: String { ExerciseIcon.parse(icon)?.color ?? groupColor }
    var muscleText: String { primary.map(Muscles.title).joined(separator: ", ") }
}

struct ExerciseRow<Trailing: View>: View {
    var exercise: LibraryExercise
    @ViewBuilder var trailing: Trailing

    init(_ exercise: LibraryExercise, @ViewBuilder trailing: () -> Trailing) {
        self.exercise = exercise
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: 12) {
            IconBadge(icon: exercise.iconId, color: exercise.iconColor, size: 42)
            VStack(alignment: .leading, spacing: 2) {
                Text(exercise.title).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
                Text([exercise.muscleText, exercise.equipmentTitle].filter { !$0.isEmpty }.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 6)
            trailing
        }
        .padding(11)
        .background(Color.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .contentShape(Rectangle())
    }
}

struct ExerciseFilter: Equatable {
    var text = ""
    var group = ""
    var gear = ""
    var kind = ""

    static let gears: [(key: String, ru: String, en: String)] = [
        ("Штанга", "Штанга", "Barbell"), ("Гантел", "Гантели", "Dumbbells"), ("Тренажёр", "Тренажёр", "Machine"), ("Блок", "Блок", "Cable"),
        ("Свой вес", "Свой вес", "Body weight"), ("Турник", "Турник", "Pull-up bar"),
    ]

    func apply(_ all: [LibraryExercise]) -> [LibraryExercise] {
        let words = text.lowercased().replacingOccurrences(of: "ё", with: "е").split(separator: " ").map(String.init)
        return all.filter { e in
            if !group.isEmpty && (group == "my" ? !e.isCustom : e.group != group) { return false }
            if !gear.isEmpty && !e.equipment.lowercased().contains(gear.lowercased()) { return false }
            if !kind.isEmpty && e.kind != kind { return false }
            if words.isEmpty { return true }
            let hay = "\(e.name) \(e.title) \(e.primary.joined(separator: " ")) \(e.muscleText) \(e.equipment)".lowercased().replacingOccurrences(of: "ё", with: "е")
            return words.allSatisfy { hay.contains($0) }
        }
    }
}

/// Search field, filters and the exercises that fit.
struct ExerciseList<Row: View>: View {
    @Binding var filter: ExerciseFilter
    var bottom: CGFloat = 30
    @ViewBuilder var row: (LibraryExercise) -> Row
    @Environment(Store.self) private var store

    var body: some View {
        let found = filter.apply(store.allExercises)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 9) {
                SearchField(text: $filter.text, prompt: L("Название, мышца или снаряд", "Name, muscle or equipment"))
                filters
                Text(countText(found.count, "упражнение", "упражнения", "упражнений", "exercise", "exercises")).font(.caption).foregroundStyle(.secondary).padding(.leading, 4).contentTransition(.numericText())
                if found.isEmpty {
                    EmptyState(icon: "magnifyingglass", title: L("Ничего не нашлось", "Nothing found"), text: L("Измени фильтр или создай своё упражнение.", "Change the filters or create your own exercise."))
                } else if filter.group.isEmpty && filter.text.isEmpty {
                    let own = found.filter(\.isCustom)
                    if !own.isEmpty { section(L("Мои упражнения", "My exercises"), own) }
                    ForEach(Muscles.groups, id: \.self) { g in
                        let part = found.filter { $0.group == g && !$0.isCustom }
                        if !part.isEmpty { section(Muscles.groupTitle(g), part) }
                    }
                } else {
                    ForEach(found) { row($0) }
                }
                Color.clear.frame(height: bottom)
            }
            .padding(.horizontal)
            .padding(.top, 6)
            .animation(Motion.snappy, value: filter)
        }
        .scrollDismissesKeyboard(.immediately)
    }

    @ViewBuilder
    private func section(_ title: String, _ list: [LibraryExercise]) -> some View {
        SectionTitle(title).padding(.top, 8)
        ForEach(list) { row($0) }
    }

    private var filters: some View {
        VStack(spacing: 8) {
            chips {
                Chip(text: L("Все", "All"), on: filter.group.isEmpty) { filter.group = "" }
                if !store.custom.isEmpty { Chip(text: L("Мои", "Mine"), icon: "sf:star.fill", on: filter.group == "my") { filter.group = filter.group == "my" ? "" : "my" } }
                ForEach(Muscles.groups, id: \.self) { g in
                    Chip(text: Muscles.groupTitle(g), on: filter.group == g, color: Color(hex: Muscles.color(g))) { filter.group = filter.group == g ? "" : g }
                }
            }
            chips {
                ForEach(LibraryExercise.kinds, id: \.self) { k in
                    Chip(text: LibraryExercise.kindTitle(k), on: filter.kind == k) { filter.kind = filter.kind == k ? "" : k }
                }
                ForEach(ExerciseFilter.gears, id: \.key) { g in
                    Chip(text: L(g.ru, g.en), on: filter.gear == g.key) { filter.gear = filter.gear == g.key ? "" : g.key }
                }
            }
        }
    }

    private func chips<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 7) { content() }.padding(.horizontal) }.padding(.horizontal, -16)
    }
}

/// The library tab.
struct ExerciseLibraryView: View {
    @State private var filter = ExerciseFilter()
    @State private var creating = false

    var body: some View {
        ExerciseList(filter: $filter, bottom: TabBar.height + 80) { e in
            NavigationLink { ExerciseDetail(id: e.id) } label: {
                ExerciseRow(e) { Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.tertiary) }
            }
            .buttonStyle(.press)
        }
        .overlay(alignment: .bottomTrailing) {
            Button { creating = true } label: { Image(systemName: "plus").font(.title2.weight(.semibold)).foregroundStyle(.white).frame(width: 56, height: 56).background(Color.accent.gradient, in: Circle()).shadow(color: .black.opacity(0.3), radius: 10, y: 4) }
                .buttonStyle(.press)
                .padding(.trailing, 18)
                .padding(.bottom, TabBar.height + 16)
                .accessibilityLabel(L("Своё упражнение", "New exercise"))
        }
        .sheet(isPresented: $creating) { ExerciseEditor(old: nil) }
    }
}

/// Picks one or several exercises.
struct ExercisePicker: View {
    var title: String
    var multiple = true
    var group = ""
    var hidden: Set<String> = []
    var done: ([String]) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var filter = ExerciseFilter()
    @State private var picked: [String] = []
    @State private var detail: LibraryExercise?
    @State private var creating = false

    var body: some View {
        NavigationStack {
            ExerciseList(filter: $filter, bottom: 100) { e in
                if !hidden.contains(e.id) {
                    let on = picked.contains(e.id)
                    ExerciseRow(e) {
                        Button { detail = e } label: { Image(systemName: "info.circle").foregroundStyle(.secondary).padding(6) }.buttonStyle(.plain).accessibilityLabel(L("Подробнее", "Details"))
                        if multiple { CheckCircle(done: on, color: .accent, size: 25) }
                    }
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(on ? Color.accent : .clear, lineWidth: 1.5))
                    .contentShape(Rectangle())
                    .onTapGesture {
                        Haptic.select()
                        if multiple { Motion.run(Motion.snappy) { if on { picked.removeAll { $0 == e.id } } else { picked.append(e.id) } } } else { done([e.id]); dismiss() }
                    }
                    .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                }
            }
            .overlay(alignment: .bottom) {
                if !picked.isEmpty {
                    Button(L("Добавить: \(picked.count)", "Add: \(picked.count)")) { done(picked); dismiss() }.buttonStyle(MainButton()).padding().transition(Motion.up)
                }
            }
            .page(title, inline: true)
            .toolbar {
                CloseButton()
                ToolbarItem(placement: .topBarTrailing) { Button { creating = true } label: { Image(systemName: "plus") }.accessibilityLabel(L("Своё упражнение", "New exercise")) }
            }
            .sheet(item: $detail) { e in NavigationStack { ExerciseDetail(id: e.id).toolbar { CloseButton() } }.sheetStyle() }
            .sheet(isPresented: $creating) { ExerciseEditor(old: nil) }
        }
        .sheetStyle()
        .onAppear { if filter.group.isEmpty { filter.group = group } }
    }
}

// MARK: Detail

struct ExerciseDetail: View {
    var id: String
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var editing = false
    @State private var adding = false
    @State private var removing = false

    var body: some View {
        ScrollView {
            if let e = store.library[id] {
                VStack(spacing: 14) {
                    header(e).staggered(0)
                    muscles(e).staggered(1)
                    StrengthCard(id: id, adding: $adding).staggered(2)
                    if !e.purposeText.isEmpty { text(L("Зачем", "What it is for"), "target", [e.purposeText]).staggered(3) }
                    if !e.tipList.isEmpty { text(L("Техника", "Technique"), "checkmark.seal.fill", e.tipList).staggered(4) }
                    text(L("Подходы и повторения", "Sets and reps"), "number", [e.repsAdvice, e.kindAbout]).staggered(5)
                    similar(e).staggered(6)
                    Color.clear.frame(height: TabBar.height + 20)
                }
                .padding(.horizontal)
            } else {
                EmptyState(icon: "questionmark.circle", title: L("Упражнение удалено", "The exercise was deleted"))
            }
        }
        .page(store.library[id]?.title ?? "", tint: store.library[id].map { Color(hex: $0.iconColor) }, inline: true)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button(L("Добавить в сегодняшнюю", "Add to today"), systemImage: "calendar.badge.plus") {
                        store.addExercise(id, store.today)
                        Snack.shared.show(L("Добавлено в сегодняшнюю тренировку", "Added to today's workout"), icon: "checkmark.circle.fill")
                    }
                    Button(L("Записать подход", "Log a set"), systemImage: "square.and.pencil") { adding = true }
                    if let e = store.library[id], e.isCustom {
                        Button(L("Изменить", "Edit"), systemImage: "pencil") { editing = true }
                        Button(L("Удалить", "Delete"), systemImage: "trash", role: .destructive) { removing = true }
                    }
                } label: { Image(systemName: "ellipsis.circle") }.accessibilityLabel(L("Действия", "Actions"))
            }
        }
        .sheet(isPresented: $editing) { ExerciseEditor(old: store.library[id]) }
        .sheet(isPresented: $adding) { RecordEditor(id: id) }
        .confirmationDialog(L("Удалить упражнение? Оно пропадёт и из программ, записи силы останутся.", "Delete the exercise? It leaves the programs too, strength records stay."), isPresented: $removing, titleVisibility: .visible) {
            Button(L("Удалить", "Delete"), role: .destructive) { store.deleteExercise(id); dismiss() }
        }
    }

    private func header(_ e: LibraryExercise) -> some View {
        Card {
            HStack(spacing: 15) {
                IconBadge(icon: e.iconId, color: e.iconColor, size: 66)
                VStack(alignment: .leading, spacing: 5) {
                    Text(e.title).font(.title3.weight(.bold))
                    Text([Muscles.groupTitle(e.group), LibraryExercise.kindTitle(e.kind), e.equipmentTitle].filter { !$0.isEmpty }.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                    HStack(spacing: 4) {
                        ForEach(1...3, id: \.self) { n in Capsule().fill(n <= e.level ? Color(hex: e.iconColor) : Color.raised).frame(width: 18, height: 5) }
                        Text(e.levelTitle).font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private func muscles(_ e: LibraryExercise) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 11) {
                SectionTitle(L("Мышцы", "Muscles"), icon: "figure.arms.open")
                Flow {
                    ForEach(e.primary, id: \.self) { m in
                        let c = Color(hex: Muscles.color(Muscles.group(of: m)))
                        Text(Muscles.title(m)).font(.subheadline.weight(.semibold)).foregroundStyle(.white).padding(.horizontal, 12).padding(.vertical, 7).background(c.gradient, in: Capsule())
                    }
                    ForEach(e.secondary, id: \.self) { m in
                        let c = Color(hex: Muscles.color(Muscles.group(of: m)))
                        Text(Muscles.title(m)).font(.subheadline).foregroundStyle(c).padding(.horizontal, 12).padding(.vertical, 7).background(c.opacity(0.13), in: Capsule())
                    }
                }
                if !e.secondary.isEmpty { Text(L("Ярким — основные, бледным — помогают.", "Bright: main muscles, pale: helpers.")).font(.caption2).foregroundStyle(.secondary) }
            }
        }
    }

    private func text(_ title: String, _ icon: String, _ lines: [String]) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 9) {
                SectionTitle(title, icon: icon)
                ForEach(lines, id: \.self) { line in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        if lines.count > 1 { Circle().fill(Color.accent).frame(width: 5, height: 5).offset(y: -2) }
                        Text(line).font(.subheadline)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func similar(_ e: LibraryExercise) -> some View {
        let main = Set(e.primary)
        let list = store.allExercises.filter { $0.id != e.id && !main.isDisjoint(with: $0.primary) }.prefix(6)
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 9) {
                SectionTitle(L("Чем заменить", "Alternatives"), icon: "arrow.triangle.2.circlepath")
                ForEach(Array(list)) { x in
                    NavigationLink { ExerciseDetail(id: x.id) } label: { ExerciseRow(x) { Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.tertiary) } }.buttonStyle(.press)
                }
            }
        }
    }
}

/// Chart of the estimated one-rep max with the records below.
struct StrengthCard: View {
    var id: String
    @Binding var adding: Bool
    @Environment(Store.self) private var store
    @State private var all = false
    @State private var picked: Date?

    private struct Point: Identifiable {
        var day: Day
        var value: Double
        var id: Int { day.ordinal }
    }

    var body: some View {
        let records = store.records(id)
        let points = best(records)
        Card {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(L("Результаты", "Results"), icon: "chart.line.uptrend.xyaxis") {
                    Button { adding = true } label: { Image(systemName: "plus.circle.fill").font(.title3) }.accessibilityLabel(L("Записать подход", "Log a set"))
                }
                if records.isEmpty {
                    Text(L("Записей пока нет. Отмечай подходы на тренировке — здесь появится график силы.", "No records yet. Log your sets and a strength chart appears here.")).font(.subheadline).foregroundStyle(.secondary)
                } else {
                    tiles(records)
                    if points.count > 1 { chart(points) }
                    ForEach(Array(records.reversed().prefix(all ? 200 : 5))) { r in row(r) }
                    if records.count > 5 { Button(all ? L("Свернуть", "Show less") : L("Показать все: \(records.count)", "Show all: \(records.count)")) { Motion.run { all.toggle() } }.font(.subheadline.weight(.semibold)) }
                }
            }
        }
    }

    /// The best estimate of each day.
    private func best(_ records: [StrengthRecord]) -> [Point] {
        var out: [Int: Point] = [:]
        for r in records where r.oneRepMax > (out[r.day.ordinal]?.value ?? 0) { out[r.day.ordinal] = Point(day: r.day, value: r.oneRepMax) }
        return out.values.sorted { $0.day < $1.day }
    }

    private func tiles(_ records: [StrengthRecord]) -> some View {
        let top = records.max { $0.oneRepMax < $1.oneRepMax }
        let heavy = records.max { $0.weight < $1.weight }
        return HStack(spacing: 9) {
            tile(L("Расчётный максимум", "Estimated max"), top.map { $0.oneRepMax > 0 ? Fmt.num($0.oneRepMax) + L(" кг", " kg") : "\($0.reps)×" } ?? "—")
            tile(L("Лучший подход", "Best set"), top.map { "\(Fmt.num($0.weight))×\($0.reps)" } ?? "—")
            tile(L("Самый тяжёлый", "Heaviest"), heavy.map { Fmt.num($0.weight) + L(" кг", " kg") } ?? "—")
        }
    }

    private func tile(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value).font(.headline.monospacedDigit()).lineLimit(1).minimumScaleFactor(0.6)
            Text(title).font(.caption2).foregroundStyle(.secondary).lineLimit(2, reservesSpace: true).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color.raised.opacity(0.7), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
    }

    private func chart(_ points: [Point]) -> some View {
        let low = (points.map(\.value).min() ?? 0) * 0.93, high = (points.map(\.value).max() ?? 1) * 1.05
        let near = picked.flatMap { d in points.min { abs($0.day.date.timeIntervalSince(d)) < abs($1.day.date.timeIntervalSince(d)) } }
        return Chart {
            ForEach(points) { p in
                AreaMark(x: .value("d", p.day.date), yStart: .value("min", low), yEnd: .value("v", p.value))
                    .foregroundStyle(LinearGradient(colors: [Color.accent.opacity(0.3), Color.accent.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                    .interpolationMethod(.monotone)
                LineMark(x: .value("d", p.day.date), y: .value("v", p.value)).foregroundStyle(Color.accent).lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round)).interpolationMethod(.monotone)
            }
            if let near {
                RuleMark(x: .value("d", near.day.date)).foregroundStyle(Color.secondary.opacity(0.4))
                PointMark(x: .value("d", near.day.date), y: .value("v", near.value)).foregroundStyle(Color.accent).symbolSize(70)
                    .annotation(position: .top, overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
                        Text("\(Fmt.num(near.value)) \(L("кг", "kg")) · \(Names.short(near.day))").font(.caption2.weight(.semibold)).padding(6).background(Color.raised, in: RoundedRectangle(cornerRadius: 8))
                    }
            }
        }
        .chartYScale(domain: low...high)
        .chartXSelection(value: $picked)
        .chartYAxis { AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) }
        .frame(height: 170)
    }

    private func row(_ r: StrengthRecord) -> some View {
        HStack {
            Text(Names.dayMonth(r.day, today: store.today)).font(.subheadline)
            if r.isMax { Text(L("максимум", "max")).font(.caption2.weight(.semibold)).padding(.horizontal, 7).padding(.vertical, 3).background(Color.warn.opacity(0.2), in: Capsule()) }
            Spacer()
            Text("\(Fmt.num(r.weight)) \(L("кг", "kg")) × \(r.reps)").font(.subheadline.weight(.semibold)).monospacedDigit()
            Menu {
                Button(L("Удалить", "Delete"), systemImage: "trash", role: .destructive) { Motion.run { store.deleteRecord(r.id) } }
            } label: { Image(systemName: "ellipsis").foregroundStyle(.secondary).frame(width: 28, height: 28).contentShape(Rectangle()) }
        }
    }
}

/// Adds a set or a tested maximum by hand.
struct RecordEditor: View {
    var id: String
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var weight = 0.0
    @State private var reps = 5.0
    @State private var day = Day.today
    @State private var isMax = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    NumberField(title: L("Вес", "Weight"), value: $weight, step: 2.5, range: 0...1000, unit: L("кг", "kg"))
                    if !isMax { NumberField(title: L("Повторения", "Reps"), value: $reps, step: 1, range: 1...100, digits: 0) }
                    Toggle(L("Это проверенный максимум на раз", "A tested one-rep max"), isOn: $isMax.animation(Motion.snappy))
                    DatePicker(L("День", "Day"), selection: $day.date, in: ...Date(), displayedComponents: .date)
                } footer: {
                    let m = Strength.oneRepMax(weight: weight, reps: isMax ? 1 : Int(reps))
                    if m > 0 { Text(L("Расчётный максимум: \(Fmt.num(m)) кг", "Estimated max: \(Fmt.num(m)) kg")).contentTransition(.numericText()) }
                }
                .rowBackground()
            }
            .page(L("Новая запись", "New record"), inline: true)
            .toolbar {
                CloseButton()
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("Сохранить", "Save")) {
                        store.addRecord(StrengthRecord(exId: id, day: day, isMax: isMax, weight: weight, reps: isMax ? 1 : max(1, Int(reps))))
                        dismiss()
                    }
                }
            }
            .keyboardDone()
        }
        .sheetStyle([.medium, .large])
        .onAppear { if let last = store.records(id).last { weight = last.weight; reps = Double(last.reps) } }
    }
}

// MARK: Own exercises

struct ExerciseEditor: View {
    var old: LibraryExercise?
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var e = LibraryExercise(id: "", name: "", group: "Грудь")
    @State private var icon = "sf:dumbbell.fill"
    @State private var color = "#0A84FF"
    @State private var tips = ""
    @State private var ready = false

    /// The computer shows this text when there is none.
    private static let noPurpose = "Своё упражнение"
    private static let gears = ["Свой вес", "Гантели", "Штанга", "Тренажёр", "Блок", "Турник", "Гиря", "Резинка", "Кардиотренажёр", "Любой"]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 13) {
                        IconButton(icon: $icon, color: $color, size: 56)
                        TextField(L("Название", "Name"), text: $e.name).font(.title3.weight(.semibold))
                    }
                }
                .rowBackground()
                Section(L("Группа", "Group")) {
                    Flow { ForEach(Muscles.groups, id: \.self) { g in Chip(text: Muscles.groupTitle(g), on: e.group == g, color: Color(hex: Muscles.color(g))) { e.group = g } } }.padding(.vertical, 4)
                }
                .rowBackground()
                Section {
                    muscleChips(main: true)
                } header: { Text(L("Основные мышцы", "Main muscles")) } footer: { Text(L("По ним считается нагрузка за неделю.", "Weekly load is counted from these.")) }
                .rowBackground()
                Section(L("Помогают", "Helpers")) { muscleChips(main: false) }.rowBackground()
                Section(L("Параметры", "Details")) {
                    Picker(L("Тип", "Type"), selection: $e.kind) { ForEach(LibraryExercise.kinds, id: \.self) { Text(LibraryExercise.kindTitle($0)).tag($0) } }
                    Picker(L("Снаряд", "Equipment"), selection: $e.equipment) {
                        Text("—").tag("")
                        ForEach(ExerciseEditor.gears, id: \.self) { g in Text(gear(g)).tag(g) }
                        if !e.equipment.isEmpty && !ExerciseEditor.gears.contains(e.equipment) { Text(gear(e.equipment)).tag(e.equipment) }
                    }
                    Picker(L("Сложность", "Level"), selection: $e.level) { ForEach(1...3, id: \.self) { Text(TrainingProgram.levelTitle(TrainingProgram.levels[$0 - 1])).tag($0) } }
                    Toggle(L("С весом тела", "Body weight"), isOn: $e.bodyweight)
                }
                .rowBackground()
                Section(L("Зачем это упражнение", "What it is for")) { TextField(L("Например: добить верх груди", "For example: finish the upper chest"), text: $e.purpose, axis: .vertical).lineLimit(1...4) }.rowBackground()
                Section(L("Техника, каждый совет с новой строки", "Technique, one tip per line")) { TextField(L("Спина прижата…", "Back against the pad…"), text: $tips, axis: .vertical).lineLimit(2...8) }.rowBackground()
            }
            .page(old == nil ? L("Своё упражнение", "New exercise") : L("Упражнение", "Exercise"), inline: true)
            .toolbar {
                CloseButton()
                ToolbarItem(placement: .confirmationAction) { Button(L("Сохранить", "Save"), action: save).disabled(e.name.trimmingCharacters(in: .whitespaces).isEmpty) }
            }
            .keyboardDone()
        }
        .sheetStyle()
        .onAppear {
            guard !ready else { return }
            ready = true
            if let old {
                e = old
                icon = old.iconId
                color = old.iconColor
                tips = old.tips.joined(separator: "\n")
                if e.purpose == ExerciseEditor.noPurpose { e.purpose = "" }
            } else {
                e.id = "my_" + Ids.new()
                e.equipment = "Гантели"
            }
        }
    }

    private func gear(_ g: String) -> String { Lang.english ? English.equipment[g] ?? g : g }

    private func muscleChips(main: Bool) -> some View {
        Flow(spacing: 7) {
            ForEach(ExerciseEditor.muscles, id: \.self) { m in
                let on = main ? e.primary.contains(m) : e.secondary.contains(m)
                if main || !e.primary.contains(m) {
                    Chip(text: Muscles.title(m), on: on, color: Color(hex: Muscles.color(Muscles.group(of: m)))) {
                        if main {
                            if on { e.primary.removeAll { $0 == m } } else { e.primary.append(m); e.secondary.removeAll { $0 == m } }
                        } else {
                            if on { e.secondary.removeAll { $0 == m } } else { e.secondary.append(m) }
                        }
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }

    /// All muscle names, group by group.
    private static let muscles: [String] = Muscles.english.keys.sorted { a, b in
        let x = Muscles.groups.firstIndex(of: Muscles.group(of: a)) ?? 9, y = Muscles.groups.firstIndex(of: Muscles.group(of: b)) ?? 9
        return (x, a) < (y, b)
    }

    private func save() {
        e.name = e.name.trimmingCharacters(in: .whitespaces)
        e.tips = tips.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        e.icon = ExerciseIcon.make(icon: icon, color: color)
        e.pattern = "custom"
        if e.purpose.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { e.purpose = ExerciseEditor.noPurpose }
        store.saveExercise(e)
        Haptic.success()
        dismiss()
    }
}
