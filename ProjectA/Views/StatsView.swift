import SwiftUI
import Charts

struct StatsView: View {
    @EnvironmentObject var store: DataStore
    @State private var detail: SheetEx? = nil
    @State private var visitsPeriod = 0

    private struct WeekBar: Identifiable {
        let id: Int
        let label: String
        let count: Int
        let current: Bool
    }

    private struct Growth: Identifiable {
        let id: String
        let name: String
        let from: String
        let to: String
        let change: Double
        let series: [Double]
    }

    private var weeks: [WeekBar] {
        let start = Days.weekStart(Date())
        var list: [WeekBar] = []
        for k in stride(from: 7, through: 0, by: -1) {
            let ws = Days.add(start, -7 * k)
            let label = k == 0 ? tr("эта", "this") : "\(Days.cal.component(.day, from: ws)).\(String(format: "%02d", Days.cal.component(.month, from: ws)))"
            list.append(WeekBar(id: k, label: label, count: store.visitsInWeek(ws), current: k == 0))
        }
        return list
    }

    private var months: [BarItem] {
        let year = Days.cal.component(.year, from: Date())
        let nowMonth = Days.cal.component(.month, from: Date())
        return (1...12).map { m in
            let first = Days.cal.date(from: DateComponents(year: year, month: m, day: 1)) ?? Date()
            let days = Days.cal.range(of: .day, in: .month, for: first)?.count ?? 30
            let n = (0..<days).filter { store.hasVisit(Days.add(first, $0)) }.count
            return BarItem(id: m, label: YearLabels.month[m - 1], value: Double(n), current: m == nowMonth)
        }
    }

    private var monthGoal: Double {
        let perWeek = (0..<7).filter { !store.planDay($0).isRest }.count
        return (Double(perWeek) * 4.3).rounded()
    }

    private var yearVisits: Int {
        let y = Days.key(Days.cal.date(from: DateComponents(year: Days.cal.component(.year, from: Date()), month: 1, day: 1)) ?? Date())
        return store.visits.filter { $0 >= y }.count
    }

    private var growth: [Growth] {
        let since = Days.key(Days.add(Days.today, -56))
        var ids: [String] = []
        for r in store.strength where !r.isMax && !ids.contains(r.exId) { ids.append(r.exId) }
        var list: [Growth] = []
        for id in ids {
            let recs = store.records(id).filter { !$0.isMax && $0.date >= since }
            guard let first = recs.first, let last = recs.last else { continue }
            let bw = store.exInfo(id)?.bodyweight ?? false
            let a = DataStore.setScore(first), b = DataStore.setScore(last)
            let change = a > 0 && recs.count >= 2 ? (b - a) / a : 0
            list.append(Growth(id: id, name: store.exName(id),
                               from: store.formatSet(first, bodyweight: bw),
                               to: store.formatSet(last, bodyweight: bw),
                               change: change,
                               series: recs.map { DataStore.setScore($0) }))
        }
        return list.sorted { $0.change > $1.change }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Caption(tr("За 8 недель", "Last 8 weeks"))
                    Text(tr("Прогресс", "Progress")).font(.system(size: 30, weight: .bold))
                }
                StatTiles()

                VStack(alignment: .leading, spacing: 10) {
                    Caption(visitsPeriod == 1 ? tr("Тренировки по месяцам · ", "Month training ") + String(Days.cal.component(.year, from: Date())) : tr("Тренировки по неделям", "Weeks of training"))
                    Picker(tr("Период", "Period"), selection: Binding(get: { visitsPeriod }, set: { v in withAnimation(Motion.smooth) { visitsPeriod = v } })) {
                        Text(tr("8 недель", "8 weeks")).tag(0)
                        Text(tr("Год", "Year")).tag(1)
                    }
                    .pickerStyle(.segmented)
                    if visitsPeriod == 1 {
                        PeriodBars(items: months, color: Color.accentColor, goal: monthGoal, goalLabel: tr("цель ≈ ", "Goal ") + String(Int(monthGoal)))
                        Text(tr("С начала года: \(yearVisits) · по дням — «Календарь → Год»","Year to date: \(yearVisits) · See Calendar → Year"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Chart(weeks) { w in
                            BarMark(x: .value(tr("Неделя", "Week"), w.label), y: .value(tr("Тренировки", "Workouts"), w.count))
                                .foregroundStyle(w.current ? Color.accentColor : Color.accentColor.opacity(0.45))
                                .cornerRadius(5)
                        }
                        .chartYAxis {
                            AxisMarks(position: .leading)
                        }
                        .frame(height: 160)
                    }
                }
                .card()

                VStack(alignment: .leading, spacing: 12) {
                    Caption(tr("Рост силы", "Strength gains"))
                    let list = growth
                    if list.isEmpty {
                        Text(tr("Отмечай упражнения галочкой и записывай вес × повторы — здесь появится рост по каждому упражнению.", "Note the ticking exercise and record the weight of the replay, and then it will grow for each exercise."))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(list) { g in
                        Button {
                            detail = SheetEx(ex: planExercise(g.id), date: Days.today)
                        } label: {
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(g.name)
                                        .font(.system(size: 15.5, weight: .semibold))
                                        .foregroundStyle(Color.primary)
                                        .lineLimit(2)
                                    Text(g.from == g.to ? g.to : "\(g.from) → \(g.to)")
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 6)
                                if g.series.count >= 2 {
                                    Chart(Array(g.series.enumerated()), id: \.offset) { item in
                                        LineMark(x: .value("i", item.offset), y: .value("v", item.element))
                                            .foregroundStyle(g.change >= 0 ? Color.okGreen : Color.warnOrange)
                                    }
                                    .chartXAxis(.hidden)
                                    .chartYAxis(.hidden)
                                    .frame(width: 64, height: 26)
                                }
                                Text(changeText(g.change))
                                    .font(.system(size: 16, weight: .bold, design: .rounded))
                                    .foregroundStyle(g.change > 0.004 ? Color.okGreen : (g.change < -0.004 ? Color.warnOrange : Color.secondary))
                                    .frame(width: 58, alignment: .trailing)
                            }
                        }
                        .buttonStyle(.plain)
                        Divider().opacity(0.4)
                    }
                }
                .card()
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 130)
        }
        .background(AppBackground())
        .sheet(item: $detail) { s in
            ExerciseSheet(ex: s.ex, date: s.date)
                .environmentObject(store)
        }
    }

    private func changeText(_ c: Double) -> String {
        let p = Int((c * 100).rounded())
        if p == 0 { return "0%" }
        return (p > 0 ? "+" : "") + "\(p)%"
    }

    // упражнение из программы (чтобы знать повторы для цели), иначе — просто по названию
    private func planExercise(_ id: String) -> PlanExercise {
        if let p = store.activeProgram {
            for d in p.days {
                if let e = d.exercises.first(where: { $0.id == id }) { return e }
            }
        }
        return PlanExercise(id: id, sets: 3, reps: "", note: "")
    }
}
