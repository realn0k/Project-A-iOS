import SwiftUI

// Награды за регулярность (те же, что на компьютере)
struct AwardItem: Identifiable {
    let id: String
    let symbol: String
    let title: String
    let desc: String
    let target: Int
    let value: Int
    let color: Color

    var done: Bool { value >= target }
    var fraction: Double { min(1, Double(value) / Double(max(1, target))) }
}

enum Awards {
    @MainActor
    static func all(_ store: DataStore) -> [AwardItem] {
        let today = Days.today
        let visits = store.visits.count
        var perMonth: [String: Int] = [:]
        var thisYear = 0
        var first = today
        let year = String(Days.cal.component(.year, from: today))
        for k in store.visits {
            perMonth[String(k.prefix(7)), default: 0] += 1
            if k.hasPrefix(year) { thisYear += 1 }
            if let d = Days.date(k), d < first { first = d }
        }
        let bestMonth = perMonth.values.max() ?? 0

        // лучшая серия недель с выполненным планом
        let target = max(1, (0..<7).filter { !store.planDay($0).isRest }.count)
        var best = 0, run = 0
        var ws = Days.weekStart(first)
        let cur = Days.weekStart(today)
        var guardCount = 0
        while ws <= cur && guardCount < 1000 {
            if store.visitsInWeek(ws) >= target {
                run += 1
                best = max(best, run)
            } else if ws < cur {
                run = 0
            }
            ws = Days.add(ws, 7)
            guardCount += 1
        }

        let goal = store.goalOf(0)
        var proteinDays = 0, suppDays = 0
        for i in 0..<730 {
            let d = Days.add(today, -i)
            if goal > 0 && store.total(d, 0) >= goal { proteinDays += 1 }
            if !store.supplements.isEmpty {
                let c = store.suppDayCounts(d)
                if c.total > 0 && c.done >= c.total { suppDays += 1 }
            }
        }
        let exIds = Set(store.strength.map { $0.exId })
        let customs = store.customExercises.count

        func a(_ id: String, _ sym: String, _ t: String, _ d: String, _ target: Int, _ v: Int, _ c: UInt32) -> AwardItem {
            AwardItem(id: id, symbol: sym, title: t, desc: d, target: target, value: min(v, target), color: Color(hex: c))
        }
        return [
            a("first", "flag.checkered", tr("Первый шаг", "Step One"), tr("Первая тренировка", "First workout"), 1, visits, 0x30D158),
            a("w10", "flame.fill", tr("Разогрев", "Warm-up"), tr("10 тренировок", "10 workouts"), 10, visits, 0xFF9F0A),
            a("w50", "figure.strengthtraining.traditional", tr("Втянулся", "Getting started"), tr("50 тренировок", "50 workouts"), 50, visits, 0xFF375F),
            a("w100", "trophy.fill", tr("Сотня", "Century"), tr("100 тренировок", "100 workouts"), 100, visits, 0xFFD60A),
            a("w250", "crown.fill", tr("Легенда зала", "Gym legend"), tr("250 тренировок", "250 workouts"), 250, visits, 0xBF5AF2),
            a("streak4", "calendar", tr("Месяц без пропусков", "Month without pass"), tr("4 недели подряд по плану", "Four consecutive weeks according to plan"), 4, best, 0x0A84FF),
            a("streak12", "bolt.fill", tr("Железная воля", "Iron Will"), tr("12 недель подряд по плану", "12 consecutive weeks according to plan"), 12, best, 0x5E5CE6),
            a("month12", "calendar.badge.checkmark", tr("Полный месяц", "Full month"), tr("12 тренировок за месяц", "12 workouts per month"), 12, bestMonth, 0x64D2FF),
            a("year100", "star.fill", tr("Год силы", "A year of strength"), tr("100 тренировок за год", "100 workouts per year"), 100, thisYear, 0xFFD60A),
            a("protein7", "fork.knife", tr("Белковый", "Protein goal"), tr("7 дней с нормой белка", "7 days with a normal protein"), 7, proteinDays, 0x30D158),
            a("protein30", "leaf.fill", tr("Белковый марафон", "Protein marathon"), tr("30 дней с нормой белка", "30 days with normal protein"), 30, proteinDays, 0x34C759),
            a("records20", "chart.line.uptrend.xyaxis", tr("Дневник силы", "Strength log"), tr("20 записанных подходов", "20 sets recorded"), 20, store.strength.count, 0xFF9F0A),
            a("pr10", "target", tr("Универсал", "Universal"), tr("Записи в 10 разных упражнениях", "Records in 10 different exercises"), 10, exIds.count, 0xFF453A),
            a("weight10", "scalemass.fill", tr("На весах", "On the balance"), tr("10 записей веса тела", "10 body weight records"), 10, store.weightLog.count, 0x64D2FF),
            a("supps14", "pills.fill", tr("Дисциплина", "Discipline"), tr("14 дней со всеми добавками", "14 days with all the supplements"), 14, suppDays, 0x30D158),
            a("custom1", "sparkles", tr("Автор", "Author"), tr("Своё упражнение","Custom exercise"), 1, customs, 0xBF5AF2)
        ]
    }

    // новые полученные награды — показать один раз
    @MainActor
    static func takeNew(_ store: DataStore) -> [AwardItem] {
        let seen = Set(UserDefaults.standard.stringArray(forKey: "awards.seen") ?? [])
        let fresh = all(store).filter { $0.done && !seen.contains($0.id) }
        if !fresh.isEmpty {
            UserDefaults.standard.set(Array(seen) + fresh.map { $0.id }, forKey: "awards.seen")
        }
        return fresh
    }
}

struct AwardsView: View {
    @EnvironmentObject var store: DataStore
    @State private var items: [AwardItem] = []
    @State private var selected: AwardItem? = nil

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Caption(tr("Получено \(items.filter { $0.done }.count) из \(items.count)","Earned \(items.filter { $0.done }.count) of \(items.count)"))
                    Text(tr("Награды", "Awards")).font(.system(size: 30, weight: .bold))
                }
                .appear()
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 12)], spacing: 16) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { i, a in
                        Button {
                            Haptic.tap()
                            withAnimation(Motion.bouncy) { selected = a }
                        } label: {
                            AwardBadge(a: a)
                        }
                        .buttonStyle(PressStyle(scale: 0.92))
                        .appear(0.03 * Double(min(i, 12)))
                    }
                }
                .card()

                VStack(alignment: .leading, spacing: 10) {
                    Caption(tr("Калькуляторы", "Calculators"))
                    NavigationLink {
                        OneRepMaxView()
                    } label: {
                        toolRow("dumbbell.fill", 0xFF9F0A, tr("Максимум на 1 раз", "One-rep max"), tr("Из веса и повторов — и проценты для подходов", "Estimate from weight and reps, with percentages for working sets"))
                    }
                    NavigationLink {
                        PlatesView()
                    } label: {
                        toolRow("circle.grid.cross.fill", 0x0A84FF, tr("Блины на гриф", "Plate calculator"), tr("Что повесить на каждую сторону", "What to put on each side"))
                    }
                }
                .card()
                .appear(0.1)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 130)
        }
        .background(AppBackground())
        .onAppear { items = sorted(Awards.all(store)) }
        .overlay {
            if let a = selected {
                ZStack {
                    Color.black.opacity(0.45).ignoresSafeArea()
                        .onTapGesture { withAnimation(Motion.smooth) { selected = nil } }
                    VStack(spacing: 12) {
                        AwardBadge(a: a, size: 96)
                        Text(a.desc).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        Text(a.done ? tr("Получено ✓", "Received ") : tr("Ещё \(a.target - a.value) до награды","\(a.target - a.value) more to earn this award"))
                            .font(.headline)
                            .foregroundStyle(a.done ? Color.okGreen : Color.accentColor)
                    }
                    .padding(28)
                    .frame(maxWidth: 300)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                    .transition(.blurScale)
                }
                .transition(.opacity)
            }
        }
    }

    private func sorted(_ list: [AwardItem]) -> [AwardItem] {
        list.sorted { x, y in
            if x.done != y.done { return x.done }
            return x.fraction > y.fraction
        }
    }

    private func toolRow(_ icon: String, _ color: UInt32, _ title: String, _ sub: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 38, height: 38)
                .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color(hex: color).gradient))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary)
                Text(sub).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}

struct AwardBadge: View {
    let a: AwardItem
    var size: CGFloat = 64

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle()
                    .fill(a.done ? AnyShapeStyle(a.color.gradient) : AnyShapeStyle(Color.white.opacity(0.08)))
                    .shadow(color: a.done ? a.color.opacity(0.55) : .clear, radius: 12)
                if !a.done {
                    Circle()
                        .trim(from: 0, to: a.fraction)
                        .stroke(a.color, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                Image(systemName: a.symbol)
                    .font(.system(size: size * 0.4, weight: .semibold))
                    .foregroundStyle(a.done ? Color.white : Color.secondary)
                    .symbolEffect(.bounce, value: a.done)
            }
            .frame(width: size, height: size)
            Text(a.title)
                .font(.system(size: size > 80 ? 18 : 12.5, weight: .semibold))
                .foregroundStyle(a.done ? Color.primary : Color.secondary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
            if size <= 80 {
                Text(a.done ? tr("получено", "received") : "\(a.value)/\(a.target)")
                    .font(.caption2)
                    .foregroundStyle(a.done ? a.color : Color.secondary)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Калькуляторы

struct OneRepMaxView: View {
    @State private var weight = ""
    @State private var reps = ""
    private let pcts = [95, 90, 85, 80, 75, 70, 65, 60]
    private let repsFor = [2, 4, 6, 8, 10, 12, 15, 18]

    private var result: Double? {
        guard let w = Double(weight.replacingOccurrences(of: ",", with: ".")), let r = Double(reps), w > 0, r >= 1, r <= 30 else { return nil }
        if r <= 1 { return w }
        let epley = w * (1 + r / 30)
        let brz = w * 36 / (37 - r)
        return (epley + brz) / 2
    }

    var body: some View {
        Form {
            Section {
                HStack {
                    TextField(tr("Вес", "Weight"), text: $weight).keyboardType(.decimalPad)
                    Text(tr("кг", "kg")).foregroundStyle(.secondary)
                }
                HStack {
                    TextField(tr("Повторы", "Reps"), text: $reps).keyboardType(.numberPad)
                    Text(tr("раз", "times")).foregroundStyle(.secondary)
                }
            } footer: {
                Text(tr("Среднее формул Эпли и Бжицки. Точнее всего по подходам до 10 повторов.", "Uses the average of the Epley and Brzycki estimates. Most accurate for up to 10 reps."))
            }
            if let rm = result {
                Section {
                    Text(Fmt.show((rm * 2).rounded() / 2) + tr(" кг", " kg"))
                        .font(.system(size: 40, weight: .bold, design: .rounded))
                        .contentTransition(.numericText())
                        .animation(Motion.smooth, value: rm)
                } header: {
                    Text(tr("Максимум на 1 раз", "One-rep max"))
                }
                Section(tr("Для рабочих подходов", "For working sets")) {
                    ForEach(0..<8, id: \.self) { i in
                        LabeledContent(tr("\(pcts[i])% · ~\(repsFor[i]) повт.","\(pcts[i])% · ~\(repsFor[i]) reps"), value: Fmt.show((rm * Double(pcts[i]) / 100 / 2.5).rounded() * 2.5) + tr(" кг", " kg"))
                    }
                }
                .transition(.blurFade)
            }
        }
        .themedList()
        .navigationTitle(tr("Максимум на 1 раз", "One-rep max"))
        .navigationBarTitleDisplayMode(.inline)
        .animation(Motion.smooth, value: result == nil)
    }
}

struct PlatesView: View {
    @State private var weight = ""
    @State private var bar = 20.0
    private let sizes: [Double] = [25, 20, 15, 10, 5, 2.5, 1.25]
    private let colors: [UInt32] = [0xFF453A, 0x0A84FF, 0xFFD60A, 0x30D158, 0xF5F5F7, 0x8E8E93, 0x636366]

    private var plates: (list: [Int], left: Double)? {
        guard let w = Double(weight.replacingOccurrences(of: ",", with: ".")), w >= bar else { return nil }
        var left = (w - bar) / 2
        var list: [Int] = []
        for (i, s) in sizes.enumerated() {
            while left + 1e-6 >= s {
                list.append(i)
                left -= s
            }
        }
        return (list, left)
    }

    var body: some View {
        Form {
            Section {
                HStack {
                    TextField(tr("Общий вес", "Total weight"), text: $weight).keyboardType(.decimalPad)
                    Text(tr("кг", "kg")).foregroundStyle(.secondary)
                }
                Picker(tr("Гриф", "Bar"), selection: $bar) {
                    Text("20").tag(20.0)
                    Text("15").tag(15.0)
                    Text("10").tag(10.0)
                    Text("EZ 7").tag(7.0)
                }
                .pickerStyle(.segmented)
            } footer: {
                Text(tr("Вес вместе с грифом. Покажу, что повесить на каждую сторону.", "Include the bar in the total weight to see which plates to load on each side."))
            }
            if let p = plates {
                Section(tr("На каждую сторону", "On each side")) {
                    HStack(spacing: 2) {
                        Capsule().fill(Color.gray).frame(width: 46, height: 8)
                        RoundedRectangle(cornerRadius: 2).fill(Color.gray.opacity(0.8)).frame(width: 8, height: 24)
                        ForEach(Array(p.list.enumerated()), id: \.offset) { k, i in
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(Color(hex: colors[i]))
                                .frame(width: sizes[i] >= 10 ? 14 : 10, height: 34 + sizes[i] * 3)
                                .transition(.scale.combined(with: .blurFade))
                        }
                        Capsule().fill(Color.gray).frame(width: 30, height: 8)
                    }
                    .frame(maxWidth: .infinity, minHeight: 120)
                    .animation(Motion.bouncy, value: p.list)
                    if p.list.isEmpty {
                        Text(tr("Только гриф — блины не нужны", "Empty bar — no plates needed")).foregroundStyle(.secondary)
                    } else {
                        Text(summary(p.list))
                    }
                    if p.left > 0.01 {
                        Text(tr("Не хватает \(Fmt.show(p.left * 2)) кг — таких мелких блинов нет","Short by \(Fmt.show(p.left * 2)) kg — smaller plates unavailable"))
                            .font(.footnote)
                            .foregroundStyle(Color.warnOrange)
                    }
                }
            }
        }
        .themedList()
        .navigationTitle(tr("Блины на гриф", "Plate calculator"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func summary(_ list: [Int]) -> String {
        var counts: [Int: Int] = [:]
        for i in list { counts[i, default: 0] += 1 }
        return counts.keys.sorted().map { Fmt.show(sizes[$0]) + tr(" кг × \(counts[$0] ?? 0)"," kg × \(counts[$0] ?? 0)") }.joined(separator: ", ")
    }
}
