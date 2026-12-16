import SwiftUI

struct CalendarTab: View {
    @EnvironmentObject var store: DataStore
    @State private var month: Date = {
        let c = Days.cal.dateComponents([.year, .month], from: Date())
        return Days.cal.date(from: c) ?? Date()
    }()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Caption("Посещения зала")
                    Text("Календарь").font(.system(size: 30, weight: .bold))
                }
                StatTiles()
                monthCard
                Text("Нажми на день, чтобы отметить или снять тренировку. Отметка ставится и сама — когда отмечаешь упражнения.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 130)
        }
        .background(Color.appBackground.ignoresSafeArea())
    }

    private var monthCard: some View {
        let first = month
        let days = Days.cal.range(of: .day, in: .month, for: first)?.count ?? 30
        let blanks = Days.dow(first)
        let cols = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)
        let monthIndex = Days.cal.component(.month, from: first) - 1
        let year = Days.cal.component(.year, from: first)
        let count = (0..<days).filter { store.hasVisit(Days.add(first, $0)) }.count
        return VStack(spacing: 12) {
            HStack {
                Button {
                    shift(-1)
                } label: {
                    Image(systemName: "chevron.left").font(.headline).frame(width: 40, height: 40)
                }
                .buttonStyle(.plain)
                Spacer()
                VStack(spacing: 0) {
                    Text("\(Days.months[monthIndex]) \(String(year))").font(.headline)
                    Text("\(count) \(Fmt.plural(count, "тренировка", "тренировки", "тренировок"))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    shift(1)
                } label: {
                    Image(systemName: "chevron.right").font(.headline).frame(width: 40, height: 40)
                }
                .buttonStyle(.plain)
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
        }
        .card(14)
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
            store.toggleVisit(d)
        } label: {
            ZStack {
                Circle()
                    .fill(visit ? Color.accentColor : Color.clear)
                if today && !visit {
                    Circle().strokeBorder(Color.accentColor, lineWidth: 2)
                }
                VStack(spacing: 1) {
                    Text("\(Days.cal.component(.day, from: d))")
                        .font(.system(size: 16, weight: visit || today ? .bold : .regular))
                        .foregroundStyle(visit ? Color.white : (future ? Color.secondary : Color.primary))
                    Circle()
                        .fill(training && !visit ? Color.secondary.opacity(0.6) : Color.clear)
                        .frame(width: 4, height: 4)
                }
            }
            .frame(height: 42)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func shift(_ n: Int) {
        Haptic.tap()
        withAnimation(.easeInOut(duration: 0.2)) {
            month = Days.cal.date(byAdding: .month, value: n, to: month) ?? month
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
            tile("\(store.visits.count)", "всего")
            tile("\(week)" + (planned > 0 ? "/\(planned)" : ""), "эта неделя")
            tile("\(store.streak)", "серия")
        }
    }

    private func tile(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(size: 26, weight: .bold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .card(14)
    }
}
