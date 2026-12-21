import SwiftUI
import Charts

// Данные за год: тепловая карта из 12 месяцев и столбики по периодам (как на компьютере)

struct YearNav: View {
    @Binding var year: Int

    var body: some View {
        HStack(spacing: 10) {
            Button {
                Haptic.tap()
                withAnimation(Motion.spring) { year -= 1 }
            } label: {
                Image(systemName: "chevron.left").font(.footnote.weight(.bold))
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Color.cardHigh))
            }
            .buttonStyle(PressStyle(scale: 0.9))
            Text(String(year))
                .font(.headline.monospacedDigit())
                .contentTransition(.numericText())
            Button {
                Haptic.tap()
                withAnimation(Motion.spring) { year += 1 }
            } label: {
                Image(systemName: "chevron.right").font(.footnote.weight(.bold))
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Color.cardHigh))
            }
            .buttonStyle(PressStyle(scale: 0.9))
            .disabled(year >= Days.cal.component(.year, from: Date()))
            .opacity(year >= Days.cal.component(.year, from: Date()) ? 0.35 : 1)
        }
    }
}

// Мини-месяц, нарисованный одним Canvas: 42 клетки без отдельных view — прокрутка не тормозит.
// levels[день] — 0…1 (0 — пусто, меньше 0 — день в будущем); outline — индекс дня с рамкой или -1
struct MonthDots: View {
    let blanks: Int
    let levels: [Double]
    let color: Color
    var outline: Int = -1
    var outlineColor: Color = .white
    var planned: [Bool] = []

    var body: some View {
        Canvas { ctx, size in
            let gap: CGFloat = 1.5
            let cw = (size.width - gap * 6) / 7
            let ch = (size.height - gap * 5) / 6
            let side = min(cw, ch)
            for (n, v) in levels.enumerated() {
                let cell = n + blanks
                let col = CGFloat(cell % 7), row = CGFloat(cell / 7)
                let r = CGRect(x: col * (cw + gap), y: row * (ch + gap), width: side, height: side)
                let path = Path(roundedRect: r, cornerRadius: 2, style: .continuous)
                let isPlanned = n < planned.count && planned[n]
                let fill: Color = v > 0 ? color.opacity(0.3 + 0.7 * min(1, v)) : Color.white.opacity(isPlanned ? 0.14 : (v < 0 ? 0.03 : 0.07))
                ctx.fill(path, with: .color(fill))
                if n == outline {
                    ctx.stroke(Path(roundedRect: r.insetBy(dx: 0.6, dy: 0.6), cornerRadius: 2, style: .continuous),
                               with: .color(outlineColor), lineWidth: 1.2)
                }
            }
        }
        .aspectRatio(7.0 / 6.0, contentMode: .fit)
    }
}

// 12 мини-месяцев; level(дата) — 0…1, насколько день «выполнен».
// Значения считаются один раз (при смене года или данных), а не на каждый кадр.
struct YearHeatView: View {
    let year: Int
    let color: Color
    let level: (Date) -> Double
    var badge: (Int) -> String = { _ in "" }
    var onMonth: ((Date) -> Void)? = nil
    var refresh: Int = 0

    @State private var months: [[Double]] = []
    @State private var badges: [String] = []
    @State private var key = ""

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
            ForEach(1...12, id: \.self) { m in
                month(m)
            }
        }
        .id(year)
        .transition(.opacity)
        .onAppear(perform: rebuild)
        .onChange(of: "\(year)-\(refresh)") { _, _ in rebuild() }
    }

    private func rebuild() {
        let k = "\(year)-\(refresh)"
        if k == key && months.count == 12 { return }
        key = k
        var all: [[Double]] = []
        var marks: [String] = []
        for m in 1...12 {
            let first = Days.cal.date(from: DateComponents(year: year, month: m, day: 1)) ?? Date()
            let days = Days.cal.range(of: .day, in: .month, for: first)?.count ?? 30
            all.append((0..<days).map { n in
                let d = Days.add(first, n)
                return d > Days.today ? -1 : level(d)
            })
            marks.append(badge(m))
        }
        months = all
        badges = marks
    }

    private func month(_ m: Int) -> some View {
        let first = Days.cal.date(from: DateComponents(year: year, month: m, day: 1)) ?? Date()
        let blanks = Days.dow(first)
        let now = Days.cal.dateComponents([.year, .month, .day], from: Date())
        let current = now.year == year && now.month == m
        let b = m - 1 < badges.count ? badges[m - 1] : ""
        let levels = m - 1 < months.count ? months[m - 1] : []
        return Button {
            if let f = onMonth {
                Haptic.tap()
                f(first)
            }
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 2) {
                    Text(Days.months[m - 1])
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(current ? Color.accentColor : Color.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                    if !b.isEmpty {
                        Text(b).font(.system(size: 10.5, weight: .bold)).foregroundStyle(color).lineLimit(1)
                    }
                }
                MonthDots(blanks: blanks, levels: levels, color: color, outline: current ? (now.day ?? 1) - 1 : -1)
            }
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(current ? Color.accentColor.opacity(0.12) : Color.cardHigh.opacity(0.55)))
        }
        .buttonStyle(PressStyle())
        .disabled(onMonth == nil)
    }
}

struct BarItem: Identifiable {
    let id: Int
    let label: String
    let value: Double
    let current: Bool
}

// Столбики за период с линией нормы
struct PeriodBars: View {
    let items: [BarItem]
    let color: Color
    var goal: Double = 0
    var goalLabel = ""
    var limit = false

    var body: some View {
        Chart {
            ForEach(items) { it in
                BarMark(x: .value(tr("Период", "Period"), it.label), y: .value(tr("Значение", "Value"), it.value))
                    .foregroundStyle(barColor(it))
                    .cornerRadius(items.count > 14 ? 2 : 5)
            }
            if goal > 0 {
                RuleMark(y: .value(tr("Норма", "Target"), goal))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .foregroundStyle(Color.white.opacity(0.4))
                    .annotation(position: .top, alignment: .trailing) {
                        Text(goalLabel).font(.caption2).foregroundStyle(.secondary)
                    }
            }
        }
        .chartXAxis {
            AxisMarks(values: axisLabels) { _ in
                AxisValueLabel()
            }
        }
        .chartYAxis { AxisMarks(position: .leading) }
        .frame(height: 170)
        .animation(Motion.smooth, value: items.map { $0.value })
    }

    private var axisLabels: [String] {
        let step = items.count > 20 ? 5 : (items.count > 14 ? 2 : 1)
        return items.enumerated().filter { $0.offset % step == 0 || $0.element.current }.map { $0.element.label }
    }

    private func barColor(_ it: BarItem) -> Color {
        if limit && goal > 0 && it.value > goal { return Color(hex: 0xFF453A) }
        if !limit && goal > 0 && it.value >= goal { return color }
        return it.current ? color : color.opacity(0.5)
    }
}

// MARK: - Питание: неделя, месяц, год

struct NutritionHistoryCard: View {
    @EnvironmentObject var store: DataStore
    @Binding var date: Date
    @State private var nutrient = 0
    @State private var period = 0
    @State private var year = Days.cal.component(.year, from: Date())
    @State private var bars: [BarItem] = []
    @State private var barsKey = ""

    var body: some View {
        let tracked = store.trackedList
        let n = tracked.contains(nutrient) ? nutrient : (tracked.first ?? 0)
        let color = Color(hex: Nutr.colors[n])
        let goal = store.goalOf(n)
        let limit = Nutr.isLimit[n]
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Caption(period == 2 ? tr("За год · ", "Year ") + String(year) : (period == 1 ? tr("Последние 30 дней", "The last 30 days") : tr("Последние 7 дней", "The last 7 days")))
                Spacer()
            }
            Picker(tr("Период", "Period"), selection: Binding(get: { period }, set: { v in withAnimation(Motion.smooth) { period = v } })) {
                Text(tr("Неделя", "Week")).tag(0)
                Text(tr("Месяц", "Month")).tag(1)
                Text(tr("Год", "Year")).tag(2)
            }
            .pickerStyle(.segmented)
            if tracked.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(tracked, id: \.self) { t in
                            Button {
                                Haptic.tap()
                                withAnimation(Motion.smooth) { nutrient = t }
                            } label: {
                                Chip(text: Nutr.titles[t], selected: t == n)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            PeriodBars(items: bars, color: color, goal: goal,
                       goalLabel: goal > 0 ? (limit ? tr("лимит ", "limit ") : tr("норма ", "target ")) + Fmt.show(goal) : "", limit: limit)
            if period == 2 {
                Text(tr("Среднее за день по месяцам — только дни с записями.", "The average daily by month is only days with notes."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack {
                    Caption(Nutr.titles[n] + tr(" по дням", " by day"))
                    Spacer()
                    YearNav(year: $year)
                }
                .padding(.top, 4)
                YearHeatView(year: year, color: color, level: { d in
                    let t = store.total(d, n)
                    if t <= 0 { return 0 }
                    if goal <= 0 { return 0.6 }
                    if limit { return t > goal ? 0.2 : 1 }
                    return min(1, t / goal)
                }, badge: { m in
                    let hit = daysHit(m, n, goal, limit)
                    return hit > 0 ? tr("\(hit) дн","\(hit) days") : ""
                }, onMonth: { first in
                    let last = Days.add(Days.cal.date(byAdding: .month, value: 1, to: first) ?? first, -1)
                    withAnimation(Motion.smooth) {
                        date = min(last, Days.today)
                        period = 1
                    }
                }, refresh: store.revision * 10 + n)
                Text(goal > 0 ? tr("Чем ярче день, тем ближе к норме. Нажми на месяц — откроется он.", "The brighter the day, the closer to normal, press for a month, it will open.") : tr("Отмечены дни с записями.", "Days marked with records."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .card()
        .onAppear {
            year = Days.cal.component(.year, from: date)
            refreshBars()
        }
        .onChange(of: currentKey) { _, _ in refreshBars() }
    }

    // столбики считаются только когда что-то поменялось, а не на каждый кадр
    private var currentNutrient: Int {
        let tracked = store.trackedList
        return tracked.contains(nutrient) ? nutrient : (tracked.first ?? 0)
    }

    private var currentKey: String {
        "\(period)-\(year)-\(currentNutrient)-\(store.revision)-\(Days.key(date))"
    }

    private func refreshBars() {
        let k = currentKey
        if k == barsKey && !bars.isEmpty { return }
        barsKey = k
        bars = items(currentNutrient)
    }

    private func items(_ n: Int) -> [BarItem] {
        if period == 2 {
            let nowYear = Days.cal.component(.year, from: Date())
            let nowMonth = Days.cal.component(.month, from: Date())
            return (1...12).map { m in
                let first = Days.cal.date(from: DateComponents(year: year, month: m, day: 1)) ?? Date()
                let days = Days.cal.range(of: .day, in: .month, for: first)?.count ?? 30
                var sum = 0.0
                var logged = 0
                for k in 0..<days {
                    let d = Days.add(first, k)
                    if d > Days.today { break }
                    let t = store.total(d, n)
                    if t > 0 {
                        sum += t
                        logged += 1
                    }
                }
                return BarItem(id: m, label: YearLabels.month[m - 1], value: logged > 0 ? sum / Double(logged) : 0,
                               current: year == nowYear && m == nowMonth)
            }
        }
        let count = period == 1 ? 30 : 7
        var seen: [String: Int] = [:]
        return (0..<count).map { i in
            let d = Days.add(date, i - count + 1)
            var label = count == 7 ? Days.short[Days.dow(d)] : String(Days.cal.component(.day, from: d))
            let k = seen[label, default: 0]
            seen[label] = k + 1
            if k > 0 { label += String(repeating: "\u{200B}", count: k) }
            return BarItem(id: i, label: label, value: store.total(d, n), current: i == count - 1)
        }
    }

    private func daysHit(_ m: Int, _ n: Int, _ goal: Double, _ limit: Bool) -> Int {
        let first = Days.cal.date(from: DateComponents(year: year, month: m, day: 1)) ?? Date()
        let days = Days.cal.range(of: .day, in: .month, for: first)?.count ?? 30
        var hit = 0
        for k in 0..<days {
            let d = Days.add(first, k)
            if d > Days.today { break }
            let t = store.total(d, n)
            if goal > 0 ? (limit ? (t > 0 && t <= goal) : t >= goal) : t > 0 { hit += 1 }
        }
        return hit
    }
}

enum YearLabels {
    static var month: [String] { [tr("янв", "Jan"), tr("фев", "Feb"), tr("мар", "Mar"), tr("апр", "Apr"), tr("май", "May"), tr("июн", "Jun"), tr("июл", "Jul"), tr("авг", "Aug"), tr("сен", "Sep"), tr("окт", "Oct"), tr("ноя", "Nov"), tr("дек", "Dec")] }
}

// MARK: - Добавки за год

struct SupplementsYearCard: View {
    @EnvironmentObject var store: DataStore
    @Binding var date: Date
    @State private var year = Days.cal.component(.year, from: Date())

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Caption(tr("Добавки за год", "Supplements this year"))
                Spacer()
                YearNav(year: $year)
            }
            YearHeatView(year: year, color: Color.okGreen, level: { d in
                let c = store.suppDayCounts(d)
                return c.total > 0 && c.done > 0 ? Double(c.done) / Double(c.total) : 0
            }, badge: { m in
                let first = Days.cal.date(from: DateComponents(year: year, month: m, day: 1)) ?? Date()
                let days = Days.cal.range(of: .day, in: .month, for: first)?.count ?? 30
                var full = 0
                for k in 0..<days {
                    let d = Days.add(first, k)
                    if d > Days.today { break }
                    let c = store.suppDayCounts(d)
                    if c.total > 0 && c.done >= c.total { full += 1 }
                }
                return full > 0 ? tr("\(full) дн","\(full) days") : ""
            }, onMonth: { first in
                let last = Days.add(Days.cal.date(byAdding: .month, value: 1, to: first) ?? first, -1)
                withAnimation(Motion.smooth) { date = min(last, Days.today) }
            }, refresh: store.revision)
            Text(tr("Яркий день — всё принято, тусклый — часть. Цифра у месяца — дни, когда принято всё.", "A bright day is all taken, a dull part is taken, a month's number is the days when everything is taken."))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .card()
    }
}
