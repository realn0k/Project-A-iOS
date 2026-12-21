import SwiftUI

struct FoodSheet: Identifiable {
    let id = UUID()
    let focus: Int
}

// Питание за день: нормы, быстрые кнопки, записи (как вкладка «Питание» на компьютере)
struct NutritionView: View {
    @EnvironmentObject var store: DataStore
    @State private var date = Days.today
    @State private var addSheet: FoodSheet? = nil
    @State private var confirmClear = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    DateBar(date: $date)
                    if store.trackedList.isEmpty {
                        emptyCard
                    } else {
                        summary
                        quickCard
                    }
                    Button {
                        addSheet = FoodSheet(focus: -1)
                    } label: {
                        Label(tr("Добавить еду", "Add food"), systemImage: "plus")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.accentColor))
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                    entries
                    if !store.trackedList.isEmpty {
                        NutritionHistoryCard(date: $date)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 130)
            }
            .background(AppBackground())
            .toolbar(.hidden, for: .navigationBar)
            .sheet(item: $addSheet) { s in
                AddFoodSheet(date: date, focus: s.focus)
                    .environmentObject(store)
            }
            .confirmationDialog(tr("Очистить день?", "Clear the day?"), isPresented: $confirmClear, titleVisibility: .visible) {
                Button(tr("Удалить записи еды", "Remove food records"), role: .destructive) { store.clearFood(date) }
                Button(tr("Отмена", "Cancel"), role: .cancel) {}
            } message: {
                Text(tr("Отметки добавок останутся.", "The extra marks will stay."))
            }
        }
    }

    private var header: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 2) {
                Caption(Days.title(date))
                Text(tr("Питание", "Nutrition")).font(.system(size: 30, weight: .bold))
            }
            Spacer()
            NavigationLink {
                NutritionSettingsView()
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 19, weight: .semibold))
                    .frame(width: 46, height: 46)
                    .background(Circle().fill(Color.card))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tr("Что считать и нормы", "What to Think And the Norms"))
        }
    }

    private var emptyCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(tr("Выбери, что считать", "Pick what to count")).font(.title3.bold())
            Text(tr("Белки, калории, углеводы, жиры, клетчатку, сахар или воду. Нормы посчитаю под твою цель.", "Track protein, calories, carbs, fat, fiber, sugar or water. Targets are based on your goal."))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            NavigationLink {
                NutritionSettingsView()
            } label: {
                Text(tr("Настроить", "Settings")).font(.headline)
            }
        }
        .card(18)
    }

    // кольца норм
    private var summary: some View {
        let list = store.trackedList
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            ForEach(list, id: \.self) { n in
                NutrTile(n: n, total: store.total(date, n), goal: store.goalOf(n))
            }
        }
    }

    private var quickCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Caption(tr("Быстро добавить", "Quickly add"))
            ForEach(store.trackedList, id: \.self) { n in
                HStack(spacing: 8) {
                    Image(systemName: Nutr.icons[n])
                        .foregroundStyle(Nutr.color(n))
                        .frame(width: 22)
                    Text(Nutr.titles[n]).font(.subheadline.weight(.semibold)).frame(width: 82, alignment: .leading)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(Nutr.quick[n], id: \.self) { v in
                                Button {
                                    var vals = Array(repeating: 0.0, count: Nutr.count)
                                    vals[n] = v
                                    store.addFood(date, name: "", values: vals)
                                    Haptic.done()
                                } label: {
                                    Text(quickLabel(n, v))
                                        .font(.system(size: 14, weight: .semibold))
                                        .padding(.horizontal, 11)
                                        .padding(.vertical, 7)
                                        .background(Capsule().fill(Color.cardHigh))
                                }
                                .buttonStyle(.plain)
                            }
                            Button {
                                addSheet = FoodSheet(focus: n)
                            } label: {
                                Text(tr("Своё…", "Custom…"))
                                    .font(.system(size: 14, weight: .semibold))
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 7)
                                    .background(Capsule().strokeBorder(Color.white.opacity(0.2)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .card()
    }

    @ViewBuilder
    private var entries: some View {
        let list = store.foodOf(date)
        let supps = store.supplements.filter { $0.hasNutrition && store.takenCount(date, $0.id) > 0 }
        if !list.isEmpty || !supps.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Caption(tr("Записи", "Records"))
                    Spacer()
                    if !list.isEmpty {
                        Button(tr("Очистить", "Clear")) { confirmClear = true }
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color.badRed)
                    }
                }
                ForEach(Array(list.reversed())) { e in
                    HStack(alignment: .top, spacing: 10) {
                        Text(e.time)
                            .font(.footnote.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 44, alignment: .leading)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entryTitle(e)).font(.subheadline.weight(.semibold))
                            let detail = entryDetail(e)
                            if !detail.isEmpty {
                                Text(detail).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Button {
                            store.removeFood(date, e.id)
                            Haptic.tap()
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 20))
                                .foregroundStyle(Color.white.opacity(0.3))
                        }
                        .buttonStyle(.plain)
                    }
                }
                ForEach(supps) { s in
                    HStack(spacing: 10) {
                        Image(systemName: Supplement.symbol(s.icon))
                            .foregroundStyle(s.tint)
                            .frame(width: 44, alignment: .leading)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(s.name + " × \(store.takenCount(date, s.id))").font(.subheadline.weight(.semibold))
                            Text(tr("из добавок · ", "from supplements · ") + suppDetail(s)).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                }
            }
            .card()
        }
    }

    private func quickLabel(_ n: Int, _ v: Double) -> String {
        "+" + ((n == Nutr.kcal || n == Nutr.water) ? Fmt.whole(v) : Fmt.show(v))
    }

    private func entryTitle(_ e: FoodEntry) -> String {
        if !e.name.isEmpty { return e.name }
        let parts = (0..<Nutr.count).filter { e.values[$0] > 0 }
        if parts.count == 1 { return Nutr.short(parts[0], e.values[parts[0]]) }
        return tr("Еда", "Food")
    }

    private func entryDetail(_ e: FoodEntry) -> String {
        let parts = (0..<Nutr.count).filter { e.values[$0] > 0 }
        if e.name.isEmpty && parts.count == 1 { return "" }
        return parts.map { String(Nutr.titles[$0].prefix(1)) + " " + Nutr.amount($0, e.values[$0]) }.joined(separator: " · ")
    }

    private func suppDetail(_ s: Supplement) -> String {
        let k = Double(store.takenCount(date, s.id))
        return (0..<Nutr.count).filter { s.nutr[$0] > 0 }.map { String(Nutr.titles[$0].prefix(1)) + " " + Nutr.amount($0, s.nutr[$0] * k) }.joined(separator: " · ")
    }
}

// листание дней ‹ Сегодня ›
struct DateBar: View {
    @Binding var date: Date

    var body: some View {
        HStack {
            Button {
                Haptic.tap()
                date = Days.add(date, -1)
            } label: {
                Image(systemName: "chevron.left").font(.headline).frame(width: 44, height: 38)
            }
            Spacer()
            Button {
                date = Days.today
            } label: {
                Text(Days.title(date)).font(.headline).foregroundStyle(Color.primary)
            }
            Spacer()
            Button {
                Haptic.tap()
                date = Days.add(date, 1)
            } label: {
                Image(systemName: "chevron.right").font(.headline).frame(width: 44, height: 38)
            }
            .disabled(date >= Days.today)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 4)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.card))
    }
}

// плитка с кольцом: съедено / норма
struct NutrTile: View {
    let n: Int
    let total: Double
    let goal: Double

    private var fraction: Double { goal > 0 ? min(1, total / goal) : 0 }
    private var over: Bool { Nutr.isLimit[n] && goal > 0 && total > goal }
    private var reached: Bool { !Nutr.isLimit[n] && goal > 0 && total >= goal * 0.98 }

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().stroke(Nutr.color(n).opacity(0.18), lineWidth: 7)
                Circle()
                    .trim(from: 0, to: CGFloat(fraction))
                    .stroke(over ? Color.badRed : Nutr.color(n), style: StrokeStyle(lineWidth: 7, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.easeOut(duration: 0.5), value: fraction)
                Image(systemName: reached ? "checkmark" : Nutr.icons[n])
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(reached ? Color.okGreen : Nutr.color(n))
            }
            .frame(width: 50, height: 50)
            VStack(alignment: .leading, spacing: 1) {
                Text(Nutr.titles[n]).font(.caption).foregroundStyle(.secondary)
                Text(valueText).font(.system(size: 17, weight: .bold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.7)
                Text(subText).font(.caption2).foregroundStyle(over ? Color.badRed : Color.secondary).lineLimit(1).minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.card))
    }

    private var valueText: String {
        (n == Nutr.kcal || n == Nutr.water ? Fmt.whole(total) : Fmt.show(total)) + " " + Nutr.units[n]
    }

    private var subText: String {
        if goal <= 0 { return tr("норма не задана", "No target") }
        if Nutr.isLimit[n] {
            return over ? tr("больше нормы на ", "more than the standard ") + Nutr.amount(n, total - goal) : tr("не больше ", "No more ") + Nutr.amount(n, goal)
        }
        if reached { return tr("норма ", "target ") + Nutr.amount(n, goal) + " ✓" }
        return tr("ещё ", "more ") + Nutr.amount(n, goal - total) + tr(" из ", " of ") + (n == Nutr.kcal || n == Nutr.water ? Fmt.whole(goal) : Fmt.show(goal))
    }
}

// Запись еды: название и любые значения
struct AddFoodSheet: View {
    @EnvironmentObject var store: DataStore
    @Environment(\.dismiss) private var dismiss
    let date: Date
    let focus: Int
    @State private var name = ""
    @State private var values = Array(repeating: "", count: Nutr.count)
    @FocusState private var focused: Int?

    private var order: [Int] {
        let tracked = store.trackedList
        return tracked + (0..<Nutr.count).filter { !tracked.contains($0) }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(tr("Что съел (необязательно)", "What you eat (optional)"), text: $name)
                }
                Section {
                    ForEach(order, id: \.self) { n in
                        HStack {
                            Image(systemName: Nutr.icons[n]).foregroundStyle(Nutr.color(n)).frame(width: 22)
                            Text(Nutr.titles[n])
                            Spacer()
                            TextField("0", text: valueBinding(n))
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 90)
                                .focused($focused, equals: n)
                            Text(Nutr.units[n]).foregroundStyle(.secondary).frame(width: 36, alignment: .leading)
                        }
                    }
                } footer: {
                    Text(kcalHint)
                }
            }
            .themedList()
            .navigationTitle(Days.title(date))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("Отмена", "Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Добавить", "Add")) { save() }.bold()
                }
            }
            .onAppear {
                if focus >= 0 { focused = focus }
            }
        }
        .presentationDetents([.large])
    }

    private func valueBinding(_ n: Int) -> Binding<String> {
        Binding(get: { values[n] }, set: { values[n] = $0 })
    }

    private func num(_ n: Int) -> Double { max(0, Fmt.parse(values[n]) ?? 0) }

    private var kcalHint: String {
        let calc = 4 * num(Nutr.protein) + 4 * num(Nutr.carbs) + 9 * num(Nutr.fat)
        if num(Nutr.kcal) <= 0 && calc > 0 { return "≈ " + Fmt.whole(calc) + tr(" ккал по БЖУ — посчитаю сам, если не укажешь калории.", " If you don't point out the calories, I'll count it myself.") }
        return tr("Можно заполнить только то, что знаешь.", "You can only fill what you know.")
    }

    private func save() {
        var vals = (0..<Nutr.count).map { min(Nutr.maxValue[$0], num($0)) }
        guard vals.contains(where: { $0 > 0 }) else {
            Haptic.error()
            return
        }
        if vals[Nutr.kcal] <= 0 {
            vals[Nutr.kcal] = (4 * vals[Nutr.protein] + 4 * vals[Nutr.carbs] + 9 * vals[Nutr.fat]).rounded()
        }
        store.addFood(date, name: name, values: vals)
        Haptic.done()
        dismiss()
    }
}

// Что считать, нормы и расчёт КБЖУ под цель
struct NutritionSettingsView: View {
    @EnvironmentObject var store: DataStore

    var body: some View {
        Form {
            Section {
                ForEach(0..<Nutr.count, id: \.self) { n in
                    Toggle(isOn: Binding(get: { store.track[n] }, set: { store.setTrack(n, $0) })) {
                        Label(Nutr.titles[n], systemImage: Nutr.icons[n])
                    }
                    .tint(Nutr.color(n))
                }
            } header: {
                Text(tr("Что считать", "What to Count"))
            }

            macrosSection

            Section {
                ForEach(store.trackedList, id: \.self) { n in
                    GoalRow(n: n)
                }
            } header: {
                Text(tr("Дневные нормы", "Daily targets"))
            } footer: {
                Text(tr("Пусто — норма считается сама. Белок считается от веса и цели (меняется в «Профиль»). Для сахара норма — верхняя граница.", "The protein is considered to be empty, the standard is considered to be the same as the weight and purpose (changed in Profile)."))
            }
        }
        .themedList()
        .navigationTitle(tr("Нормы питания", "Nutrition targets"))
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private var macrosSection: some View {
        let m = store.currentMacros
        Section {
            Toggle(tr("Считать КБЖУ под цель", "Calculate calorie and macro targets"), isOn: Binding(get: { store.autoMacros }, set: { store.setProfile([("autoMacros", $0 ? "1" : "0")]) }))
            if store.autoMacros {
                Picker(tr("Режим", "Mode"), selection: Binding(get: { store.dietGoal }, set: { store.setProfile([("dietGoal", $0)]) })) {
                    Text(tr("По цели профиля", "By profile purpose")).tag("auto")
                    Text(tr("Сушка", "Cut")).tag("cut")
                    Text(tr("Поддержание", "Maintenance")).tag("maintain")
                    Text(tr("Набор", "Bulk")).tag("bulk")
                }
                if m.diet != "maintain" {
                    Picker(tr("Темп", "Pace"), selection: Binding(get: { store.dietPace }, set: { store.setProfile([("dietPace", String($0))]) })) {
                        Text(tr("Мягко", "Softly.")).tag(0)
                        Text(tr("Обычно", "Usually")).tag(1)
                        Text(tr("Быстро", "Fast")).tag(2)
                    }
                    .pickerStyle(.segmented)
                }
                Picker(tr("Активность вне зала", "Activity outside the room"), selection: Binding(get: { store.activity }, set: { store.setProfile([("activity", $0)]) })) {
                    Text(tr("Сидячая", "Sedentary")).tag("low")
                    Text(tr("Средняя", "Average")).tag("mid")
                    Text(tr("Высокая", "High")).tag("high")
                }
                if m.ready {
                    LabeledContent(tr("Базовый обмен", "Basal metabolic rate"), value: Fmt.whole(m.bmr) + tr(" ккал", " kcal"))
                    LabeledContent("× " + String(format: "%.2f", m.factor).replacingOccurrences(of: ".", with: ",") + tr(" с тренировками", " with workouts"),
                                   value: Fmt.whole((m.tdee / 10).rounded() * 10) + tr(" ккал", " kcal"))
                    LabeledContent(dietName(m), value: Fmt.whole(m.kcal) + tr(" ккал", " kcal"))
                    HStack(spacing: 8) {
                        macroTile(tr("Белки", "Protein"), Fmt.whole(m.protein) + tr(" г"," g"), Nutr.protein)
                        macroTile(tr("Жиры", "Fat"), Fmt.whole(m.fat) + tr(" г"," g"), Nutr.fat)
                        macroTile(tr("Углеводы", "Carbs"), Fmt.whole(m.carbs) + tr(" г"," g"), Nutr.carbs)
                    }
                    .padding(.vertical, 4)
                } else {
                    Text(tr("Чтобы посчитать, укажи пол, возраст, вес и рост в «Профиле».", "Enter your sex, age, weight and height in Profile to calculate targets."))
                        .font(.footnote)
                        .foregroundStyle(Color.warnOrange)
                }
            }
        } header: {
            Text(tr("Калории и БЖУ под цель", "Caloria and BLU for purpose"))
        } footer: {
            Text(tr("Формула Миффлина — Сан Жеора с учётом активности и тренировок в неделю. Своя норма калорий ниже важнее расчёта.", "The Mifflin formula is San Jeora, with activity and training per week, and the calories are lower than the calories."))
        }
    }

    private func dietName(_ m: MacroPlan) -> String {
        let pct = Int((abs(m.adjust) * 100).rounded())
        if m.diet == "cut" { return tr("Сушка −\(pct)%","Cut −\(pct)%") }
        if m.diet == "bulk" { return tr("Набор +\(pct)%","Bulk +\(pct)%") }
        return tr("Поддержание", "Maintenance")
    }

    private func macroTile(_ title: String, _ value: String, _ n: Int) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.system(size: 17, weight: .bold, design: .rounded)).foregroundStyle(Nutr.color(n))
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.cardHigh))
    }
}

struct GoalRow: View {
    @EnvironmentObject var store: DataStore
    let n: Int
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack {
            Image(systemName: Nutr.icons[n]).foregroundStyle(Nutr.color(n)).frame(width: 22)
            Text(Nutr.titles[n])
            Spacer()
            if n == Nutr.protein {
                Text(store.proteinGoal > 0 ? Nutr.amount(n, store.proteinGoal) : tr("укажи вес", "Show me the weight.")).foregroundStyle(.secondary)
            } else {
                TextField(store.autoGoal(n) > 0 ? Fmt.whole(store.autoGoal(n)) : "—", text: $text)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 90)
                    .focused($focused)
                    .onSubmit(commit)
                    .onChange(of: focused) { _, f in if !f { commit() } }
                Text(Nutr.units[n]).foregroundStyle(.secondary).frame(width: 36, alignment: .leading)
            }
        }
        .onAppear {
            let c = store.goalCustom(n)
            text = c > 0 ? Fmt.show(c) : ""
        }
    }

    private func commit() {
        let v = Fmt.parse(text) ?? 0
        if abs(v - store.goalCustom(n)) > 0.001 {
            store.setGoalCustom(n, min(Nutr.maxValue[n], max(0, v)))
        }
    }
}
