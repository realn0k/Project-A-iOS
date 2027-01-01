import Charts
import SwiftUI

/// A followed value by days or by months, with every day of these months below.
struct FoodHistory: View {
    enum Period: String, CaseIterable { case week, month, year }

    private struct Column: Identifiable {
        var id: Int
        var label: String
        var value: Double
        /// The day or month that is going on now.
        var now = false
    }

    /// The last day of the chart.
    var end: Day
    var open: (Day) -> Void
    @Environment(Store.self) private var store
    @State private var period: Period = .week
    @State private var chosen: Metric?
    /// 0 is the last twelve months, then whole years back.
    @State private var back = 0
    @State private var columns: [Column] = []
    @State private var values: [Int: Double] = [:]
    @State private var average = 0.0
    @State private var hits = 0
    @State private var logged = 0

    private var metric: Metric { chosen.flatMap { store.tracked.contains($0) ? $0 : nil } ?? store.tracked.first ?? .protein }

    var body: some View {
        let m = metric, goal = store.goal(m)
        Card {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(L("История", "History"), icon: "chart.bar.fill") {
                    if average > 0 { Text(L("в среднем \(Fmt.num(average, 0)) \(m.unit)", "average \(Fmt.num(average, 0)) \(m.unit)")).font(.caption).foregroundStyle(.secondary).monospacedDigit().contentTransition(.numericText()) }
                }
                Picker("", selection: $period.animation(Motion.spring)) {
                    Text(L("7 дней", "7 days")).tag(Period.week)
                    Text(L("30 дней", "30 days")).tag(Period.month)
                    Text(L("Год", "Year")).tag(Period.year)
                }
                .pickerStyle(.segmented)
                if store.tracked.count > 1 { metrics(m) }
                if period == .year { years }
                chart(m, goal)
                if logged > 0 { Text(summary(m, goal)).font(.caption).foregroundStyle(.secondary) }
                if period == .year {
                    HeatMap(from: back == 0 ? store.today - 364 : firstMonth, to: back == 0 ? store.today : firstMonth.addingMonths(12) - 1, color: Color(hex: m.color), value: { shade($0, m, goal) }, tap: open).id(back)
                }
            }
        }
        .onChange(of: "\(period.rawValue) \(m.rawValue) \(back) \(end.ordinal) \(goal)", initial: true) { _, _ in count() }
        .onChange(of: store.food) { _, _ in count() }
        .onChange(of: store.suppTaken) { _, _ in count() }
    }

    private func metrics(_ m: Metric) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) { ForEach(store.tracked) { t in Chip(text: t.title, icon: "sf:" + t.icon, on: t == m, color: Color(hex: t.color)) { chosen = t } } }.padding(.horizontal)
        }
        .padding(.horizontal, -16)
    }

    private var years: some View {
        HStack {
            step("chevron.left", 1, back < 20, L("Прошлый год", "Previous year"))
            Spacer()
            Text(back == 0 ? L("Последние 12 месяцев", "Last 12 months") : String(store.today.year - back)).font(.subheadline.weight(.semibold)).monospacedDigit().contentTransition(.numericText())
            Spacer()
            step("chevron.right", -1, back > 0, L("Следующий год", "Next year"))
        }
    }

    private func step(_ icon: String, _ by: Int, _ on: Bool, _ label: String) -> some View {
        Button { Haptic.select(); Motion.run { back += by } } label: { Image(systemName: icon).font(.footnote.weight(.bold)).frame(width: 34, height: 30).background(Color.raised, in: Capsule()) }
            .buttonStyle(.press)
            .disabled(!on)
            .opacity(on ? 1 : 0.35)
            .accessibilityLabel(label)
    }

    private func chart(_ m: Metric, _ goal: Double) -> some View {
        Chart {
            ForEach(columns) { c in
                BarMark(x: .value("x", c.label), y: .value("y", c.value), width: .ratio(0.64)).foregroundStyle(tint(c, m, goal)).cornerRadius(columns.count > 14 ? 2 : 5)
            }
            if goal > 0 { RuleMark(y: .value("goal", goal)).foregroundStyle(Color.secondary.opacity(0.6)).lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4])) }
        }
        .chartXAxis { AxisMarks(values: labels) { _ in AxisValueLabel() } }
        .chartYAxis { AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) }
        .frame(height: 160)
    }

    /// A month does not fit a label under every bar, and there is no room for one at the edges.
    private var labels: [String] {
        let every = columns.count > 14 ? 5 : 1
        return columns.enumerated().filter { $0.offset % every == every / 2 }.map(\.element.label)
    }

    private var firstMonth: Day { back == 0 ? store.today.monthStart.addingMonths(-11) : Day(year: store.today.year - back, month: 1, day: 1) }

    private func good(_ v: Double, _ m: Metric, _ goal: Double) -> Bool { v > 0 && goal > 0 && (m.isLimit ? v <= goal : v >= goal) }

    private func tint(_ c: Column, _ m: Metric, _ goal: Double) -> Color {
        if m.isLimit && goal > 0 && c.value > goal { return .bad }
        return Color(hex: m.color).opacity(good(c.value, m, goal) || c.now ? 1 : 0.5)
    }

    private func summary(_ m: Metric, _ goal: Double) -> String {
        guard goal > 0 else { return countText(logged, "день с записями", "дня с записями", "дней с записями", "day with entries", "days with entries") }
        return m.isLimit ? L("В пределах лимита: \(hits) из \(logged) дней с записями", "Within the limit: \(hits) of \(logged) days with entries")
            : L("Норма набрана: \(hits) из \(logged) дней с записями", "Goal reached: \(hits) of \(logged) days with entries")
    }

    private func shade(_ d: Day, _ m: Metric, _ goal: Double) -> Double? {
        guard let v = values[d.ordinal] else { return nil }
        if goal <= 0 { return 0.6 }
        return m.isLimit ? (v > goal ? 0.15 : 1) : min(1, v / goal)
    }

    /// Counted once after a change, not on every frame.
    private func count() {
        let m = metric, goal = store.goal(m)
        func total(_ d: Day) -> Double { store.totals(d)[m.rawValue] }
        var out: [Column] = [], seen: [Int: Double] = [:]
        if period == .year {
            let start = firstMonth
            for i in 0..<12 {
                let first = start.addingMonths(i)
                var sum = 0.0, n = 0
                for d in (0..<first.daysInMonth).map({ first + $0 }) where d <= store.today {
                    let v = total(d)
                    if v > 0 { seen[d.ordinal] = v; sum += v; n += 1 }
                }
                out.append(Column(id: first.ordinal, label: Names.monthsShort[first.month - 1], value: n > 0 ? sum / Double(n) : 0, now: first == store.today.monthStart))
            }
        } else {
            let n = period == .week ? 7 : 30
            for d in (0..<n).map({ end - (n - 1) + $0 }) {
                let v = total(d)
                if v > 0 { seen[d.ordinal] = v }
                out.append(Column(id: d.ordinal, label: n == 7 ? Names.weekdaysShort[d.weekday] : Names.short(d), value: v, now: d == store.today))
            }
        }
        Motion.run {
            columns = out
            values = seen
            logged = seen.count
            average = seen.isEmpty ? 0 : seen.values.reduce(0, +) / Double(seen.count)
            hits = seen.values.filter { good($0, m, goal) }.count
        }
    }
}
