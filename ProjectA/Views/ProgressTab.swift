import SwiftUI
import Charts

// Прогресс: рост силы, календарь посещений и вес тела
struct ProgressTab: View {
    @State private var part = 0

    var body: some View {
        ZStack {
            switch part {
            case 1: CalendarTab().transition(.blurFade)
            case 2: BodyWeightView().transition(.blurFade)
            case 3: NavigationStack { AwardsView().toolbar(.hidden, for: .navigationBar) }.transition(.blurFade)
            default: StatsView().transition(.blurFade)
            }
        }
        .animation(Motion.smooth, value: part)
        .safeAreaInset(edge: .top, spacing: 0) {
            Picker("Раздел", selection: $part) {
                Text("Сила").tag(0)
                Text("Календарь").tag(1)
                Text("Вес").tag(2)
                Text("Награды").tag(3)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(.ultraThinMaterial)
        }
    }
}

struct BodyWeightView: View {
    @EnvironmentObject var store: DataStore
    @State private var text = ""
    @State private var date = Days.today
    @State private var period = 2
    @FocusState private var focused: Bool

    private struct Point: Identifiable {
        let id: String
        let date: Date
        let value: Double
    }

    private var allPoints: [Point] {
        store.weightLog.compactMap { w in
            guard let d = Days.date(w.date) else { return nil }
            return Point(id: w.date, date: d, value: w.value)
        }
    }

    private var points: [Point] {
        let from: Date = period == 0 ? Days.add(Days.today, -92) : (period == 1 ? Days.add(Days.today, -366) : .distantPast)
        return allPoints.filter { $0.date >= from }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Caption(store.bmiText)
                    Text("Вес тела").font(.system(size: 30, weight: .bold))
                }

                HStack(spacing: 10) {
                    statTile(store.bodyWeight > 0 ? Fmt.show(store.bodyWeight) + " кг" : "—", "сейчас")
                    statTile(changeText(days: 30), "за 30 дней")
                    statTile(changeText(days: 3650), "за всё время")
                }

                VStack(alignment: .leading, spacing: 10) {
                    Caption("Записать вес")
                    HStack(spacing: 10) {
                        TextField("кг", text: $text)
                            .keyboardType(.decimalPad)
                            .focused($focused)
                            .font(.system(size: 22, weight: .semibold, design: .rounded))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.cardHigh))
                        DatePicker("", selection: $date, in: ...Days.today, displayedComponents: .date)
                            .labelsHidden()
                        Button {
                            save()
                        } label: {
                            Image(systemName: "checkmark")
                                .font(.headline)
                                .frame(width: 48, height: 48)
                                .background(Circle().fill(Color.accentColor))
                                .foregroundStyle(.white)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .card()

                if allPoints.count >= 2 {
                    VStack(alignment: .leading, spacing: 10) {
                        Caption("График")
                        Picker("Период", selection: Binding(get: { period }, set: { v in withAnimation(Motion.smooth) { period = v } })) {
                            Text("3 месяца").tag(0)
                            Text("Год").tag(1)
                            Text("Всё").tag(2)
                        }
                        .pickerStyle(.segmented)
                        Chart(points) { p in
                            LineMark(x: .value("Дата", p.date), y: .value("Вес", p.value))
                                .interpolationMethod(.catmullRom)
                                .foregroundStyle(Color.accentColor)
                            PointMark(x: .value("Дата", p.date), y: .value("Вес", p.value))
                                .foregroundStyle(Color.accentColor)
                                .symbolSize(28)
                        }
                        .chartYScale(domain: yDomain)
                        .frame(height: 200)
                    }
                    .card()
                }

                if !store.weightLog.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Caption("История")
                        ForEach(Array(store.weightLog.reversed().prefix(30))) { w in
                            HStack {
                                Text(Days.date(w.date).map { Days.dateShort($0) } ?? w.date)
                                Spacer()
                                Text(Fmt.show(w.value) + " кг").font(.body.weight(.semibold).monospacedDigit())
                                Button {
                                    store.deleteWeight(w.date)
                                } label: {
                                    Image(systemName: "xmark.circle.fill").foregroundStyle(Color.white.opacity(0.3))
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                    .card()
                } else {
                    Text("Записывай вес раз в неделю утром натощак — график покажет, идёшь ли ты к цели.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 130)
        }
        .background(AppBackground())
        .scrollDismissesKeyboard(.interactively)
    }

    private var yDomain: ClosedRange<Double> {
        let vals = points.map { $0.value }
        let lo = (vals.min() ?? 60) - 1
        let hi = (vals.max() ?? 80) + 1
        return lo...hi
    }

    private func changeText(days: Int) -> String {
        guard let last = store.weightLog.last else { return "—" }
        let since = Days.key(Days.add(Days.today, -days))
        guard let first = store.weightLog.first(where: { $0.date >= since }), first.date != last.date else { return "—" }
        let d = last.value - first.value
        return (d > 0 ? "+" : (d < 0 ? "−" : "")) + Fmt.show(abs(d)) + " кг"
    }

    private func statTile(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.system(size: 19, weight: .bold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.7)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.card))
    }

    private func save() {
        guard let w = Fmt.parse(text), w >= 25, w <= 350 else {
            Haptic.error()
            return
        }
        store.setBodyWeight(w, date: date)
        text = ""
        focused = false
        Haptic.done()
    }
}
