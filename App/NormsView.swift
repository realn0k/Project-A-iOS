import SwiftUI

/// Profile, daily goals and what is tracked.
struct NormsView: View {
    @Environment(Store.self) private var store
    @State private var weight = 0.0

    var body: some View {
        let n = store.norms
        List {
            Section(L("О тебе", "About you")) {
                Picker(L("Пол", "Sex"), selection: text("sex")) { Text(L("Мужской", "Male")).tag("m"); Text(L("Женский", "Female")).tag("f"); Text("—").tag("") }
                NumberField(title: L("Возраст", "Age"), value: number("age"), step: 1, range: 0...110, digits: 0)
                NumberField(title: L("Рост", "Height"), value: number("height"), step: 1, range: 0...240, unit: L("см", "cm"), digits: 0)
                NumberField(title: L("Вес", "Weight"), value: $weight, step: 0.5, range: 0...400, unit: L("кг", "kg"), digits: 1)
                Picker(L("Активность вне зала", "Activity outside the gym"), selection: text("activity", "low")) {
                    Text(L("Сижу", "Sitting")).tag("low")
                    Text(L("Хожу", "Walking")).tag("mid")
                    Text(L("Много двигаюсь", "Very active")).tag("high")
                }
                Picker(L("Цель тренировок", "Training goal"), selection: text("goal", "mass")) { ForEach(TrainingProgram.goals, id: \.self) { Text(TrainingProgram.goalTitle($0)).tag($0) } }
            }
            .rowBackground()
            Section {
                Toggle(L("Считать калории и БЖУ за меня", "Count calories and macros for me"), isOn: store.profileFlag("autoMacros"))
                if n.autoMacros {
                    Picker(L("Вес тела", "Body weight"), selection: text("dietGoal", n.diet)) {
                        Text(L("Сбросить", "Lose")).tag("cut")
                        Text(L("Держать", "Keep")).tag("maintain")
                        Text(L("Набрать", "Gain")).tag("bulk")
                    }
                    if n.diet != "maintain" {
                        Picker(L("Темп", "Pace"), selection: text("dietPace", "1")) {
                            Text(L("Мягко", "Gentle")).tag("0")
                            Text(L("Средне", "Medium")).tag("1")
                            Text(L("Быстро", "Fast")).tag("2")
                        }
                    }
                    if n.bmr > 0 {
                        row(L("Обмен в покое", "Resting energy"), "\(Fmt.whole(n.bmr)) \(Metric.kcal.unit)")
                        row(L("С учётом активности", "With activity"), "\(Fmt.whole(n.bmr * n.activityFactor)) \(Metric.kcal.unit)")
                        row(L("План на день", "Daily plan"), "\(Fmt.whole(n.plannedKcal)) \(Metric.kcal.unit)")
                    } else {
                        Text(L("Заполни возраст, рост и вес.", "Fill in age, height and weight.")).font(.subheadline).foregroundStyle(Color.warn)
                    }
                }
            } header: { Text(L("Калории", "Calories")) } footer: { Text(L("Это расчёт по формуле Миффлина — Сан Жеора, а не назначение врача.", "Counted with the Mifflin–St Jeor formula, not medical advice.")) }
            .rowBackground()
            Section(L("Белок", "Protein")) {
                Toggle(L("Своё количество на кг", "My own amount per kg"), isOn: store.profileFlag("customPerKg"))
                if n.customPerKg { NumberField(title: L("Грамм на кг веса", "Grams per kg"), value: number("proteinPerKg", 1.8), step: 0.1, range: 0.5...4, digits: 1) }
                row(L("Норма белка", "Protein goal"), "\(Fmt.whole(n.goal(.protein))) \(Metric.protein.unit) (\(Fmt.num(n.perKg)) \(L("г/кг", "g/kg")))")
            }
            .rowBackground()
            Section {
                ForEach(store.tracked) { m in metric(m, n, on: true) }
                    .onMove { from, to in
                        var list = store.tracked
                        list.move(fromOffsets: from, toOffset: to)
                        store.setTracked(list)
                    }
                ForEach(Metric.allCases.filter { !store.tracked.contains($0) }) { m in metric(m, n, on: false) }
            } header: { Text(L("Что отслеживать", "What to track")) } footer: { Text(L("Первый показатель показывается большим кольцом. Удерживай и тяни, чтобы поменять порядок. Пустая норма считается сама.", "The first value gets the big ring. Hold and drag to reorder. An empty goal is counted automatically.")) }
            .rowBackground()
            Color.clear.frame(height: 60).listRowBackground(Color.clear)
        }
        .page(L("Профиль и нормы", "Profile and goals"), inline: true)
        .keyboardDone()
        .animation(Motion.spring, value: store.tracked)
        .animation(Motion.spring, value: n.autoMacros)
        .onAppear { weight = store.bodyWeight ?? 0 }
        .onChange(of: weight) { _, new in if new >= 20, new != store.bodyWeight { store.setWeight(new, on: store.today) } }
    }

    private func text(_ key: String, _ fallback: String = "") -> Binding<String> { store.profileBinding(key, fallback) }

    private func number(_ key: String, _ fallback: Double = 0) -> Binding<Double> {
        Binding(get: { store.profile[key].flatMap(Fmt.double) ?? fallback }, set: { store.setProfile(key, $0 > 0 ? Fmt.file($0) : nil) })
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack { Text(title); Spacer(); Text(value).foregroundStyle(.secondary).monospacedDigit().contentTransition(.numericText()) }.font(.subheadline)
    }

    private func metric(_ m: Metric, _ n: Norms, on: Bool) -> some View {
        HStack(spacing: 11) {
            Button {
                Haptic.select()
                Motion.run { store.setTracked(on ? store.tracked.filter { $0 != m } : store.tracked + [m]) }
            } label: { Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.title3).foregroundStyle(on ? Color(hex: m.color) : .secondary).contentTransition(.symbolEffect(.replace)) }
                .buttonStyle(.plain)
            Label(m.title, systemImage: m.icon).labelStyle(TightLabel()).font(.subheadline).foregroundStyle(on ? .primary : .secondary)
            Spacer(minLength: 4)
            if on {
                if m == .protein {
                    Text("\(Fmt.whole(n.goal(m))) \(m.unit)").font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
                } else {
                    let auto = n.auto(m)
                    TextField(auto > 0 ? Fmt.whole(auto) : L("норма", "goal"), text: Binding(get: { store.profile["goal.\(m.rawValue)"] ?? "" }, set: { v in
                        let x = Fmt.double(v) ?? 0
                        store.setProfile("goal.\(m.rawValue)", x > 0 ? Fmt.file(x) : nil)
                    }))
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
                    .font(.subheadline.weight(.semibold))
                    .frame(width: 76)
                    Text(m.unit).font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
    }
}
