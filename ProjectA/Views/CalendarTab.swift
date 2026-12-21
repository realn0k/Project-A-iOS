import SwiftUI

// Календарь посещений: месяц или весь год
struct CalendarTab: View {
    @EnvironmentObject var store: DataStore
    @State private var yearMode = false
    @State private var dir: CGFloat = 1
    @State private var month: Date = {
        let c = Days.cal.dateComponents([.year, .month], from: Date())
        return Days.cal.date(from: c) ?? Date()
    }()

    private var year: Int { Days.cal.component(.year, from: month) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Caption(tr("Посещения зала", "Gym visits"))
                    Text(tr("Календарь", "Calendar")).font(.system(size: 30, weight: .bold))
                }
                .appear()
                StatTiles().appear(0.04)
                Picker(tr("Вид", "View"), selection: Binding(get: { yearMode }, set: { v in Motion.run(Motion.spring) { yearMode = v } })) {
                    Text(tr("Месяц", "Month")).tag(false)
                    Text(tr("Год", "Year")).tag(true)
                }
                .pickerStyle(.segmented)
                .appear(0.08)
                Group {
                    if yearMode {
                        yearCard
                            .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.96)), removal: .blurFade))
                    } else {
                        monthCard
                            .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 1.03)), removal: .blurFade))
                    }
                }
                .appear(0.12)
                Text(yearMode
                     ? tr("Зелёные — дни в зале. Нажми на месяц, чтобы открыть его.", "Green marks gym days. Tap a month to open it.")
                     : tr("Нажми на день, чтобы отметить или снять тренировку. Смахни влево или вправо — другой месяц.", "Press the day to celebrate or to take off the training, to the left or to the right, another month."))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 130)
        }
        .background(AppBackground())
    }

    // MARK: месяц

    private var monthCard: some View {
        let first = month
        let days = Days.cal.range(of: .day, in: .month, for: first)?.count ?? 30
        let blanks = Days.dow(first)
        let cols = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)
        let monthIndex = Days.cal.component(.month, from: first) - 1
        let count = (0..<days).filter { store.hasVisit(Days.add(first, $0)) }.count
        return VStack(spacing: 12) {
            HStack {
                navButton("chevron.left") { shift(-1) }
                Spacer()
                VStack(spacing: 0) {
                    Text(Days.months[monthIndex] + " " + String(year)).font(.headline)
                        .contentTransition(.numericText())
                    Text(String(count) + " " + Fmt.plural(count, tr("тренировка", "workout"), tr("тренировки", "workouts"), tr("тренировок", "workouts")))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .contentTransition(.numericText())
                }
                Spacer()
                navButton("chevron.right") { shift(1) }
            }
            LazyVGrid(columns: cols, spacing: 6) {
                ForEach(Days.short, id: \.self) { name in
                    Text(name).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                }
                ForEach(0..<(blanks + days), id: \.self) { i in
                    if i < blanks {
                        Color.clear.frame(height: 42)
                    } else {
                        dayCell(Days.add(first, i - blanks))
                    }
                }
            }
            .id(first)
            .transition(.asymmetric(insertion: .move(edge: dir > 0 ? .trailing : .leading).combined(with: .blurFade),
                                    removal: .blurFade))
        }
        .card(14)
        .contentShape(Rectangle())
        .simultaneousGesture(
            DragGesture(minimumDistance: 30)
                .onEnded { v in
                    if abs(v.translation.width) > abs(v.translation.height) && abs(v.translation.width) > 50 {
                        shift(v.translation.width < 0 ? 1 : -1)
                    }
                }
        )
    }

    private func dayCell(_ d: Date) -> some View {
        let visit = store.hasVisit(d)
        let today = d == Days.today
        let future = d > Days.today
        let training = !store.planDay(Days.dow(d)).isRest
        return Button {
            guard !future else {
                Haptic.error()
                return
            }
            Haptic.tap()
            Motion.run(Motion.bouncy) { store.toggleVisit(d) }
        } label: {
            ZStack {
                Circle()
                    .fill(visit ? Color.okGreen : Color.clear)
                    .scaleEffect(visit ? 1 : 0.4)
                if today && !visit {
                    Circle().strokeBorder(Color.accentColor, lineWidth: 2)
                }
                VStack(spacing: 1) {
                    Text(String(Days.cal.component(.day, from: d)))
                        .font(.system(size: 16, weight: visit || today ? .bold : .regular))
                        .foregroundStyle(visit ? Color.black : (future ? Color.secondary : Color.primary))
                    Circle()
                        .fill(training && !visit ? Color.secondary.opacity(0.6) : Color.clear)
                        .frame(width: 4, height: 4)
                }
            }
            .frame(height: 42)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(scale: 0.88))
    }

    // MARK: год

    private var yearCard: some View {
        let first = Days.cal.date(from: DateComponents(year: year, month: 1, day: 1)) ?? month
        let last = Days.cal.date(from: DateComponents(year: year, month: 12, day: 31)) ?? month
        let total = store.visits.filter { $0 >= Days.key(first) && $0 <= Days.key(last) }.count
        return VStack(spacing: 14) {
            HStack {
                navButton("chevron.left") { shiftYear(-1) }
                Spacer()
                VStack(spacing: 0) {
                    Text(String(year) + tr(" год", " year")).font(.headline).contentTransition(.numericText())
                    Text(String(total) + " " + Fmt.plural(total, tr("тренировка", "workout"), tr("тренировки", "workouts"), tr("тренировок", "workouts")) + tr(" за год", " Year"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .contentTransition(.numericText())
                }
                Spacer()
                navButton("chevron.right") { shiftYear(1) }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 12) {
                ForEach(1...12, id: \.self) { m in
                    miniMonth(m)
                }
            }
            .id(year)
            .transition(.asymmetric(insertion: .move(edge: dir > 0 ? .trailing : .leading).combined(with: .blurFade), removal: .blurFade))
        }
        .card(14)
        .contentShape(Rectangle())
        .simultaneousGesture(
            DragGesture(minimumDistance: 30)
                .onEnded { v in
                    if abs(v.translation.width) > abs(v.translation.height) && abs(v.translation.width) > 50 {
                        shiftYear(v.translation.width < 0 ? 1 : -1)
                    }
                }
        )
    }

    private func miniMonth(_ m: Int) -> some View {
        let first = Days.cal.date(from: DateComponents(year: year, month: m, day: 1)) ?? month
        let days = Days.cal.range(of: .day, in: .month, for: first)?.count ?? 30
        let blanks = Days.dow(first)
        let todayComps = Days.cal.dateComponents([.year, .month], from: Date())
        let current = todayComps.year == year && todayComps.month == m
        let dates = (0..<days).map { Days.add(first, $0) }
        let levels: [Double] = dates.map { d in store.hasVisit(d) ? 1 : (d > Days.today ? -1 : 0) }
        let planned: [Bool] = dates.map { store.isTrainingDay($0) }
        let visits = levels.filter { $0 > 0 }.count
        let todayIndex = dates.firstIndex(of: Days.today) ?? -1
        return Button {
            Haptic.tap()
            dir = 1
            Motion.run(Motion.spring) {
                month = first
                yearMode = false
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
                    if visits > 0 {
                        Text(String(visits)).font(.system(size: 11, weight: .bold)).foregroundStyle(Color.okGreen)
                    }
                }
                MonthDots(blanks: blanks, levels: levels, color: Color.okGreen,
                          outline: todayIndex, outlineColor: Color.accentColor, planned: planned)
            }
            .padding(8)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(current ? Color.accentColor.opacity(0.12) : Color.cardHigh.opacity(0.55))
            )
        }
        .buttonStyle(PressStyle())
    }

    // MARK: навигация

    private func navButton(_ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.headline)
                .frame(width: 40, height: 40)
                .background(Circle().fill(Color.cardHigh.opacity(0.7)))
        }
        .buttonStyle(PressStyle(scale: 0.9))
    }

    private func shift(_ n: Int) {
        Haptic.tap()
        dir = CGFloat(n)
        Motion.run(Motion.spring) {
            month = Days.cal.date(byAdding: .month, value: n, to: month) ?? month
        }
    }

    private func shiftYear(_ n: Int) {
        Haptic.tap()
        dir = CGFloat(n)
        Motion.run(Motion.spring) {
            month = Days.cal.date(byAdding: .year, value: n, to: month) ?? month
        }
    }
}

// три плитки: всего, на этой неделе, серия
struct StatTiles: View {
    @EnvironmentObject var store: DataStore

    var body: some View {
        let week = store.visitsInWeek(Days.weekStart(Date()))
        let planned = (0..<7).filter { !store.planDay($0).isRest }.count
        HStack(spacing: 10) {
            tile(String(store.visits.count), tr("всего", "Total"), "flame.fill", Color.warnOrange)
            tile(String(week) + (planned > 0 ? "/" + String(planned) : ""), tr("эта неделя", "this week"), "calendar", Color.accentColor)
            tile(String(store.streak), tr("серия", "streak"), "bolt.fill", Color.okGreen)
        }
    }

    private func tile(_ value: String, _ label: String, _ icon: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(color)
            Text(value)
                .font(.system(size: 26, weight: .bold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .contentTransition(.numericText())
                .animation(Motion.spring, value: value)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .card(14)
    }
}
