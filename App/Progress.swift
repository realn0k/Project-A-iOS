import Charts
import SwiftUI

/// Numbers of the progress tab. They are counted when the tab opens, not on every tap elsewhere.
struct ProgressData {
    struct Week: Identifiable {
        var start: Day
        var visits: Int
        var volume: Double
        var id: Int { start.ordinal }
        var label: String { Names.short(start) }
    }

    struct Lift: Identifiable {
        var id: String
        var title: String
        var icon: String
        var color: String
        var now: Double
        var first: Double
        var points: [Double]
        var last: Day
        var gain: Double { first > 0 ? (now / first - 1) * 100 : 0 }
    }

    struct Point: Identifiable {
        var day: Day
        var value: Double
        var id: Int { day.ordinal }
    }

    struct Meal: Identifiable {
        var day: Day
        var kcal: Double
        var protein: Double
        var id: Int { day.ordinal }
    }

    var weeks: [Week] = []
    var months: [Int] = []
    var month = 0
    var lastMonth = 0
    var total = 0
    var streak = 0
    var bestStreak = 0
    var goal = 3
    var lifts: [Lift] = []
    var weights: [Point] = []
    var trend: Double?
    var muscles: [(group: String, sets: Double)] = []
    var meals: [Meal] = []
    var awards: [Award] = []

    init() {}

    init(_ store: Store) {
        let today = store.today
        weeks = VisitStats.byWeek(store.visits, weeks: 12, today: today).map { w in
            Week(start: w.start, visits: w.count, volume: (0..<7).reduce(0.0) { $0 + store.volume(w.start + $1) })
        }
        months = VisitStats.byMonth(store.visits, year: today.year)
        month = VisitStats.count(store.visits, from: today.monthStart, to: today)
        let before = today.monthStart.addingMonths(-1)
        lastMonth = VisitStats.count(store.visits, from: before, to: today.monthStart - 1)
        total = store.visits.count
        goal = max(1, store.active?.daysPerWeek ?? 3)
        let s = VisitStats.weekStreak(store.visits, perWeek: goal, today: today)
        streak = s.current
        bestStreak = s.best

        for (id, all) in Dictionary(grouping: store.strength, by: \.exId) {
            guard let e = store.library[id] else { continue }
            var best: [Day: Double] = [:]
            for r in all { best[r.day] = max(best[r.day] ?? 0, r.oneRepMax) }
            let days = best.keys.sorted()
            guard days.count > 1, let last = days.last, let first = best[days[0]], first > 0 else { continue }
            let points = days.map { best[$0] ?? 0 }
            lifts.append(Lift(id: id, title: e.title, icon: e.iconId, color: e.iconColor, now: points.suffix(3).max() ?? 0, first: first, points: points, last: last))
        }
        lifts.sort { ($0.last, $0.points.count) > ($1.last, $1.points.count) }

        weights = store.weights.keys.sorted().map { Point(day: $0, value: store.weights[$0] ?? 0) }
        trend = BodyStats.trend(weights.map { ($0.day, $0.value) }, days: 30, today: today)

        var load: [String: Double] = [:]
        for i in 0..<7 {
            let day = today - i
            for m in store.muscleSets(store.exercises(day), done: day) { load[m.group, default: 0] += m.sets }
        }
        for g in Muscles.groups where g != "Кардио" && g != "Шея" { muscles.append((group: g, sets: load[g] ?? 0)) }

        meals = (0..<14).reversed().map { i in
            let t = store.totals(today - i)
            return Meal(day: today - i, kcal: t[Metric.kcal.rawValue], protein: t[Metric.protein.rawValue])
        }
        awards = Awards.all(store.awardFacts())
    }
}

struct ProgressScreen: View {
    @Environment(Store.self) private var store
    @State private var router = Router.shared
    @State private var data = ProgressData()

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 14) {
                    tiles.staggered(0)
                    VisitsCard(data: data).staggered(1)
                    LiftsCard(lifts: data.lifts).staggered(2)
                    BalanceCard(muscles: data.muscles)
                    WeightCard(points: data.weights, trend: data.trend)
                    bodyLinks
                    FoodStatsCard(meals: data.meals)
                    AwardsRow(awards: data.awards)
                    tools
                    Color.clear.frame(height: TabBar.height + 24)
                }
                .padding(.horizontal)
                .padding(.top, 4)
            }
            .page(L("Прогресс", "Progress"))
            .toolbar { SettingsButton() }
        }
        .onChange(of: router.tab == .progress, initial: true) { _, on in if on { refresh() } }
        .onChange(of: router.sheet == nil) { _, closed in if closed && router.tab == .progress { refresh() } }
    }

    private func refresh() { Motion.run { data = ProgressData(store) } }

    private var tiles: some View {
        let change = data.month - data.lastMonth
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
            StatTile(title: L("За этот месяц", "This month"), value: "\(data.month)", icon: "flame.fill", color: .warn,
                     note: data.lastMonth == 0 ? "" : L("в прошлом \(data.lastMonth)", "last month \(data.lastMonth)") + (change > 0 ? " ▲" : ""))
            StatTile(title: L("Недель подряд", "Weeks in a row"), value: "\(data.streak)", icon: "bolt.fill", color: .good, note: L("рекорд \(data.bestStreak)", "best \(data.bestStreak)"))
        }
    }

    private var bodyLinks: some View {
        HStack(spacing: 10) {
            link(L("Замеры", "Measurements"), "ruler.fill", "#64D2FF") { MeasuresView() }
            link(L("Фото", "Photos"), "photo.on.rectangle.angled", "#BF5AF2") { PhotosView() }
        }
    }

    private var tools: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(L("Калькуляторы", "Calculators"), icon: "function")
            HStack(spacing: 10) {
                link(L("Блины", "Plates"), "circle.circle.fill", "#FF453A") { ScrollView { Card { PlateCalculator(total: 60) }.padding() }.keyboardDone().page(L("Блины на штангу", "Plate calculator"), inline: true) }
                link(L("Максимум", "One-rep max"), "bolt.fill", "#FF9F0A") { ScrollView { Card { MaxCalculator() }.padding() }.keyboardDone().page(L("Максимум на раз", "One-rep max"), inline: true) }
            }
        }
    }

    private func link<D: View>(_ title: String, _ icon: String, _ color: String, @ViewBuilder _ to: @escaping () -> D) -> some View {
        NavigationLink { to() } label: {
            HStack(spacing: 11) {
                IconBadge(icon: "sf:" + icon, color: color, size: 38)
                Text(title).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.tertiary)
            }
            .padding(12)
            .background(Color.card, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(Color.line, lineWidth: 1))
        }
        .buttonStyle(.press)
    }
}

// MARK: Cards

struct VisitsCard: View {
    var data: ProgressData
    @State private var mode = "weeks"

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(L("Тренировки", "Workouts"), icon: "dumbbell.fill") { Text(L("всего \(data.total)", "\(data.total) in total")).font(.caption).foregroundStyle(.secondary) }
                Picker("", selection: $mode.animation(Motion.spring)) {
                    Text(L("Недели", "Weeks")).tag("weeks")
                    Text(L("Месяцы", "Months")).tag("months")
                    Text(L("Тоннаж", "Volume")).tag("volume")
                }
                .pickerStyle(.segmented)
                chart.frame(height: 170)
            }
        }
    }

    @ViewBuilder
    private var chart: some View {
        switch mode {
        case "months":
            Chart(Array(data.months.enumerated()), id: \.offset) { i, n in
                BarMark(x: .value("m", Names.monthsShort[i]), y: .value("n", n), width: .ratio(0.6)).foregroundStyle(Color.accent.gradient).cornerRadius(5)
                    .annotation(position: .top) { if n > 0 { Text("\(n)").font(.caption2.weight(.semibold)).foregroundStyle(.secondary) } }
            }
            .chartYAxis(.hidden)
        case "volume":
            Chart(data.weeks) { w in
                BarMark(x: .value("w", w.label), y: .value("kg", w.volume / 1000), width: .ratio(0.62)).foregroundStyle(Color.good.gradient).cornerRadius(5)
            }
            .chartXAxis { AxisMarks(values: labels) { _ in AxisValueLabel() } }
            .chartYAxis { AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { v in AxisGridLine(); AxisValueLabel { if let x = v.as(Double.self) { Text(L("\(Fmt.num(x)) т", "\(Fmt.num(x)) t")) } } } }
        default:
            Chart {
                ForEach(data.weeks) { w in
                    BarMark(x: .value("w", w.label), y: .value("n", w.visits), width: .ratio(0.62)).foregroundStyle(w.visits >= data.goal ? Color.good.gradient : Color.accent.gradient).cornerRadius(5)
                }
                RuleMark(y: .value("goal", data.goal)).foregroundStyle(Color.secondary.opacity(0.6)).lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .annotation(position: .top, alignment: .leading) { Text(L("план \(data.goal)", "plan \(data.goal)")).font(.caption2).foregroundStyle(.secondary) }
            }
            .chartXAxis { AxisMarks(values: labels) { _ in AxisValueLabel() } }
            .chartYAxis { AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) }
        }
    }

    /// Every third week gets a label.
    private var labels: [String] { data.weeks.enumerated().filter { $0.offset % 3 == 2 }.map(\.element.label) }
}

struct Sparkline: View {
    var values: [Double]
    var color: Color

    var body: some View {
        GeometryReader { geo in
            let low = values.min() ?? 0, high = max(low + 0.001, values.max() ?? 1)
            let w = geo.size.width, h = geo.size.height
            Path { p in
                for (i, v) in values.enumerated() {
                    let x = values.count < 2 ? w / 2 : w * CGFloat(i) / CGFloat(values.count - 1)
                    let y = h - h * CGFloat((v - low) / (high - low))
                    if i == 0 { p.move(to: CGPoint(x: x, y: y)) } else { p.addLine(to: CGPoint(x: x, y: y)) }
                }
            }
            .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }
}

struct LiftsCard: View {
    var lifts: [ProgressData.Lift]
    @State private var all = false

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(L("Рост силы", "Strength"), icon: "chart.line.uptrend.xyaxis")
                if lifts.isEmpty {
                    Text(L("Запиши подходы хотя бы на двух тренировках — здесь появится рост в каждом упражнении.", "Log sets in at least two workouts to see growth in every exercise.")).font(.subheadline).foregroundStyle(.secondary)
                }
                ForEach(lifts.prefix(all ? 100 : 5)) { l in
                    NavigationLink { ExerciseDetail(id: l.id) } label: {
                        HStack(spacing: 11) {
                            IconBadge(icon: l.icon, color: l.color, size: 36)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(l.title).font(.subheadline.weight(.medium)).lineLimit(1)
                                Text(L("максимум ≈ \(Fmt.num(l.now)) кг", "max ≈ \(Fmt.num(l.now)) kg")).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 4)
                            Sparkline(values: Array(l.points.suffix(14)), color: Color(hex: l.color)).frame(width: 58, height: 24)
                            Text("\(Fmt.signed(l.gain, 0))%").font(.subheadline.weight(.bold)).monospacedDigit().foregroundStyle(l.gain > 0.5 ? Color.good : l.gain < -0.5 ? Color.bad : Color.secondary).frame(width: 52, alignment: .trailing)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.press)
                }
                if lifts.count > 5 { Button(all ? L("Свернуть", "Show less") : L("Все упражнения: \(lifts.count)", "All exercises: \(lifts.count)")) { Motion.run { all.toggle() } }.font(.subheadline.weight(.semibold)) }
            }
        }
    }
}

/// Sets per muscle group in the last seven days.
struct BalanceCard: View {
    var muscles: [(group: String, sets: Double)]

    var body: some View {
        let top = max(20, muscles.map(\.sets).max() ?? 0)
        Card {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(L("Нагрузка за 7 дней", "Load in 7 days"), icon: "figure.arms.open")
                ForEach(muscles, id: \.group) { m in
                    HStack(spacing: 10) {
                        Text(Muscles.groupTitle(m.group)).font(.caption.weight(.medium)).frame(width: 62, alignment: .leading)
                        Bar(value: m.sets / top, color: Color(hex: Muscles.color(m.group)), height: 9)
                        Text(Fmt.num(m.sets)).font(.caption.weight(.semibold)).monospacedDigit().frame(width: 32, alignment: .trailing)
                    }
                }
                Text(L("Подходы на группу мышц. Для роста обычно хватает 10–20 в неделю.", "Sets per muscle group. 10–20 a week are usually enough to grow.")).font(.caption2).foregroundStyle(.secondary)
            }
        }
    }
}

struct FoodStatsCard: View {
    var meals: [ProgressData.Meal]
    @Environment(Store.self) private var store
    @State private var protein = true

    var body: some View {
        let days = meals.filter { (protein ? $0.protein : $0.kcal) > 0 }
        let average = days.isEmpty ? 0 : days.reduce(0) { $0 + (protein ? $1.protein : $1.kcal) } / Double(days.count)
        let goal = store.goal(protein ? .protein : .kcal)
        if meals.contains(where: { $0.kcal > 0 || $0.protein > 0 }) {
            Card {
                VStack(alignment: .leading, spacing: 12) {
                    SectionTitle(L("Питание за 2 недели", "Food in 2 weeks"), icon: "fork.knife") {
                        Text(L("в среднем \(Fmt.whole(average))", "average \(Fmt.whole(average))")).font(.caption).foregroundStyle(.secondary).contentTransition(.numericText())
                    }
                    Picker("", selection: $protein.animation(Motion.spring)) { Text(Metric.protein.title).tag(true); Text(Metric.kcal.title).tag(false) }.pickerStyle(.segmented)
                    Chart {
                        ForEach(meals) { m in
                            let v = protein ? m.protein : m.kcal
                            BarMark(x: .value("d", "\(m.day.dayOfMonth)"), y: .value("v", v), width: .ratio(0.62)).foregroundStyle(goal > 0 && v >= goal ? Color.good.gradient : Color(hex: protein ? Metric.protein.color : Metric.kcal.color).gradient).cornerRadius(4)
                        }
                        if goal > 0 { RuleMark(y: .value("goal", goal)).foregroundStyle(Color.secondary.opacity(0.6)).lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4])) }
                    }
                    .chartYAxis { AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) }
                    .frame(height: 150)
                }
            }
        }
    }
}

// MARK: Awards

struct AwardBadge: View {
    var award: Award
    var size: CGFloat = 62

    var body: some View {
        ZStack {
            Circle().fill(award.got ? AnyShapeStyle(Color(hex: award.color).gradient) : AnyShapeStyle(Color.raised))
            Image(systemName: award.icon).font(.system(size: size * 0.38, weight: .semibold)).foregroundStyle(award.got ? Color.white : .secondary)
            if !award.got && award.share > 0 { Circle().trim(from: 0, to: award.share).stroke(Color(hex: award.color), style: StrokeStyle(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90)).padding(1.5) }
        }
        .frame(width: size, height: size)
        .shadow(color: award.got ? Color(hex: award.color).opacity(0.35) : .clear, radius: 7, y: 3)
    }
}

struct AwardsRow: View {
    var awards: [Award]

    var body: some View {
        let got = awards.filter(\.got)
        // Earned ones first, then the closest to be earned.
        let list: [Award] = Array(got.reversed()) + awards.filter { !$0.got }.sorted { $0.share > $1.share }
        VStack(alignment: .leading, spacing: 11) {
            SectionTitle(L("Награды", "Awards"), icon: "trophy.fill") {
                Button(L("Все: \(got.count) из \(awards.count)", "All: \(got.count) of \(awards.count)")) { Router.shared.sheet = .awards }.font(.caption.weight(.semibold))
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 13) {
                    ForEach(Array(list.prefix(10))) { a in
                        Button { Router.shared.sheet = .awards } label: {
                            VStack(spacing: 6) {
                                AwardBadge(award: a)
                                Text(a.title).font(.caption2.weight(.medium)).lineLimit(2, reservesSpace: true).multilineTextAlignment(.center)
                            }
                            .frame(width: 76)
                        }
                        .buttonStyle(.press)
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 5)
            }
            .padding(.horizontal, -16)
        }
    }
}

struct AwardsView: View {
    @Environment(Store.self) private var store
    @State private var awards: [Award] = []
    @State private var picked: Award?

    var body: some View {
        let got = awards.filter(\.got).count
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    VStack(spacing: 8) {
                        ZStack {
                            Ring(value: awards.isEmpty ? 0 : Double(got) / Double(awards.count), color: .warn, width: 10)
                            VStack(spacing: 0) { Text("\(got)").font(.system(size: 34, weight: .bold, design: .rounded)); Text(L("из \(awards.count)", "of \(awards.count)")).font(.caption).foregroundStyle(.secondary) }
                        }
                        .frame(width: 118, height: 118)
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 12)], spacing: 16) {
                        ForEach(Array(awards.enumerated()), id: \.element.id) { i, a in
                            Button { Haptic.select(); picked = a } label: {
                                VStack(spacing: 7) {
                                    AwardBadge(award: a, size: 70)
                                    Text(a.title).font(.caption.weight(.semibold)).lineLimit(2, reservesSpace: true).multilineTextAlignment(.center)
                                }
                            }
                            .buttonStyle(.press)
                            .staggered(i / 3)
                        }
                    }
                }
                .padding()
            }
            .page(L("Награды", "Awards"), tint: .warn, inline: true)
            .toolbar { CloseButton() }
            .sheet(item: $picked) { a in
                VStack(spacing: 14) {
                    AwardBadge(award: a, size: 108)
                    Text(a.title).font(.title2.weight(.bold))
                    Text(a.about).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    if a.got { Label(L("Получена", "Earned"), systemImage: "checkmark.seal.fill").foregroundStyle(Color.good).font(.headline) } else {
                        Bar(value: a.share, color: Color(hex: a.color)).frame(maxWidth: 220)
                        Text(L("\(a.value) из \(a.goal)", "\(a.value) of \(a.goal)")).font(.subheadline.weight(.semibold)).monospacedDigit()
                    }
                }
                .padding(24)
                .sheetStyle([.height(340)])
            }
        }
        .sheetStyle()
        .onAppear { awards = Awards.all(store.awardFacts()) }
    }
}
