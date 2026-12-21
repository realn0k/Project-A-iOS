import SwiftUI
import UIKit

// Анкета «Подобрать под меня» — 8 шагов, как на компьютере, потом 3 варианта программы
struct WizardView: View {
    @EnvironmentObject var store: DataStore
    @Environment(\.dismiss) private var dismiss
    @State private var step = 0
    @State private var q = Questionnaire()
    @State private var ageText = ""
    @State private var weightText = ""
    @State private var heightText = ""
    @State private var results: [TrainingProgram] = []
    @State private var preview: TrainingProgram? = nil
    @State private var loading = false
    @State private var prefilled = false
    @State private var forward = true
    var onFinish: (() -> Void)? = nil

    private let steps = 8

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if results.isEmpty {
                    ProgressView(value: Double(step + 1), total: Double(steps))
                        .tint(Color.accentColor)
                        .padding(.horizontal, 20)
                        .padding(.top, 8)
                        .animation(Motion.spring, value: step)
                    ScrollView {
                        VStack(alignment: .leading, spacing: 18) {
                            Caption(tr("Шаг \(step + 1) из \(steps)","Step \(step + 1) of \(steps)"))
                            stepContent
                        }
                        .padding(20)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .id(step)
                        .transition(.asymmetric(insertion: .move(edge: forward ? .trailing : .leading).combined(with: .blurFade),
                                                removal: .move(edge: forward ? .leading : .trailing).combined(with: .blurFade)))
                    }
                    .scrollDismissesKeyboard(.interactively)
                    bottomBar
                } else {
                    resultList
                        .transition(.opacity.combined(with: .scale(scale: 0.97)))
                }
            }
            .background(AppBackground())
            .navigationTitle(results.isEmpty ? tr("Подбор программы", "Selection of the programme") : tr("Твои варианты", "Your options"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("Закрыть", "Close")) { dismiss() }
                }
            }
            .onAppear(perform: prefill)
            .overlay {
                if loading {
                    VStack(spacing: 14) {
                        ProgressView().scaleEffect(1.4)
                        Text(tr("Подбираю упражнения и объём…", "Choosing exercises and training volume…")).font(.headline)
                    }
                    .padding(28)
                    .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.cardHigh))
                }
            }
            .navigationDestination(item: $preview) { p in
                ProgramDetailView(program: p, fromCatalog: true, onAdopt: { adopted() })
            }
        }
    }

    // MARK: шаги

    @ViewBuilder
    private var stepContent: some View {
        switch step {
        case 0:
            title(tr("Как тебя зовут?", "What's your name?"), tr("Имя будет в названии программы.", "Your program title will include your name."))
            field(tr("Имя", "Name"), text: $q.name, keyboard: .default)
        case 1:
            title(tr("Пол", "Sex"), tr("Чтобы точнее посчитать нормы и подобрать акценты.", "Used to estimate nutrition targets and tailor your program."))
            options([("m", tr("Мужской", "Male"), "figure.stand"), ("f", tr("Женский", "Female"), "figure.stand.dress")], selection: $q.sex)
        case 2:
            title(tr("Сколько тебе лет?", "How old are you?"), tr("Для новичков постарше и подростков — щадящие варианты.", "Older beginners and teenagers get gentler options."))
            field(tr("Возраст", "Age"), text: $ageText, keyboard: .numberPad)
        case 3:
            title(tr("Вес и рост", "Weight and height"), tr("Нужны для нормы белка и калорий.", "Used to estimate protein and calorie targets."))
            field(tr("Вес, кг", "Weight, kg"), text: $weightText, keyboard: .decimalPad)
            field(tr("Рост, см", "Height, cm"), text: $heightText, keyboard: .decimalPad)
        case 4:
            title(tr("Какая цель?", "What's the target?"), "")
            options([("mass", tr("Набрать мышечную массу", "Build muscle"), "figure.strengthtraining.traditional"),
                     ("strength", tr("Стать сильнее", "Get stronger"), "scalemass.fill"),
                     ("fat", tr("Похудеть", "Lose weight"), "flame.fill"),
                     ("tone", tr("Форма и здоровье", "Form and health"), "heart.fill")], selection: $q.goal)
        case 5:
            title(tr("Опыт в зале", "Training experience"), "")
            options([("beginner", tr("Новичок — меньше года", "Newcomer — Less Than a Year"), "1.circle.fill"),
                     ("intermediate", tr("Средний — 1–3 года", "Average 1 - 3 years"), "2.circle.fill"),
                     ("advanced", tr("Опытный — больше 3 лет", "Experienced — Over 3 Years"), "3.circle.fill")], selection: $q.level)
        case 6:
            title(tr("В какие дни сможешь ходить в зал?", "What days can you go to the gym?"), tr("Отметь от 2 до 6 дней — программа встанет ровно на них.", "Choose 2 to 6 days. Your plan will follow this schedule."))
            HStack(spacing: 6) {
                ForEach(0..<7, id: \.self) { i in
                    let on = q.weekDays.contains(i)
                    Button {
                        toggleDay(i)
                    } label: {
                        VStack(spacing: 6) {
                            Text(Days.short[i])
                                .font(.system(size: 17, weight: .bold))
                            Image(systemName: on ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 15, weight: .semibold))
                                .contentTransition(.symbolEffect(.replace))
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 74)
                        .background(
                            RoundedRectangle(cornerRadius: 15, style: .continuous)
                                .fill(on ? Color.accentColor : Color.card)
                                .shadow(color: on ? Color.accentColor.opacity(0.4) : Color.clear, radius: 8, y: 3)
                        )
                        .foregroundStyle(on ? Color.white : Color.primary)
                    }
                    .buttonStyle(PressStyle(scale: 0.9))
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(daysTitle)
                    .font(.headline)
                    .contentTransition(.numericText())
                    .animation(Motion.spring, value: q.weekDays.count)
                Text(daysHint)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .card(16)
        default:
            title(tr("Белок", "Protein"), proteinHint)
            Toggle(tr("Своё значение", "Custom value"), isOn: $q.customPerKg)
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.card))
            if q.customPerKg {
                Stepper(value: $q.perKg, in: 1.0...3.0, step: 0.1) {
                    Text(Fmt.show(q.perKg) + tr(" г/кг", " g/kg"))
                        .font(.headline)
                }
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.card))
            }
        }
    }

    private func title(_ t: String, _ sub: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(t).font(.system(size: 28, weight: .bold))
            if !sub.isEmpty { Text(sub).font(.subheadline).foregroundStyle(.secondary) }
        }
    }

    private func field(_ placeholder: String, text: Binding<String>, keyboard: UIKeyboardType) -> some View {
        TextField(placeholder, text: text)
            .keyboardType(keyboard)
            .font(.system(size: 22, weight: .semibold))
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.card))
    }

    private func options(_ items: [(String, String, String)], selection: Binding<String>) -> some View {
        VStack(spacing: 10) {
            ForEach(items.indices, id: \.self) { i in
                let it = items[i]
                Button {
                    Haptic.tap()
                    selection.wrappedValue = it.0
                } label: {
                    HStack(spacing: 14) {
                        Image(systemName: it.2)
                            .font(.system(size: 22))
                            .frame(width: 34)
                            .foregroundStyle(selection.wrappedValue == it.0 ? Color.white : Color.accentColor)
                        Text(it.1).font(.headline)
                        Spacer()
                        if selection.wrappedValue == it.0 { Image(systemName: "checkmark").font(.headline) }
                    }
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(selection.wrappedValue == it.0 ? Color.accentColor : Color.card))
                    .foregroundStyle(selection.wrappedValue == it.0 ? Color.white : Color.primary)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var bottomBar: some View {
        HStack(spacing: 12) {
            if step > 0 {
                Button {
                    Haptic.tap()
                    forward = false
                    Motion.run(Motion.spring) { step -= 1 }
                } label: {
                    Text(tr("Назад", "Back"))
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.cardHigh))
                }
                .buttonStyle(PressStyle())
                .transition(.move(edge: .leading).combined(with: .blurFade))
            }
            Button(action: next) {
                Text(step == steps - 1 ? tr("Подобрать", "Find a plan") : tr("Далее", "Next"))
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(canGo ? Color.accentColor : Color.cardHigh))
                    .foregroundStyle(.white)
                    .animation(Motion.smooth, value: canGo)
            }
            .buttonStyle(PressStyle())
        }
        .animation(Motion.spring, value: step > 0)
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
    }

    // MARK: результат

    private var resultList: some View {
        List {
            Section {
                Text(tr("Три варианта под цель «\(Names.goal(q.goal).lowercased())»: ","Three options for \(Names.goal(q.goal).lowercased()): ") + Days.list(q.weekDays) + tr(". Открой любой, посмотри дни и оценку и выбери.", ". Open a program to see the schedule and score."))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Section {
                ForEach(results) { p in
                    Button {
                        preview = p
                    } label: {
                        ProgramRow(program: p)
                    }
                    .foregroundStyle(Color.primary)
                }
            }
            Section {
                Button(tr("Пройти заново", "Go over again")) {
                    forward = false
                    Motion.run(Motion.spring) {
                        results = []
                        step = 0
                    }
                }
            }
        }
        .themedList()
    }

    // MARK: логика

    private var weight: Double { Fmt.parse(weightText) ?? 0 }

    private var proteinHint: String {
        var t = tr("Рекомендация для тебя: ", "Recommendation for you: ") + Fmt.show(recommended) + tr(" г на 1 кг веса", " g/ 1 kg weight")
        if weight > 0 { t += " = " + Fmt.whole(recommended * weight) + tr(" г в день", " g/day") }
        return t + "."
    }
    private var recommended: Double { DataStore.recommendPerKg(sex: q.sex, age: Int(ageText) ?? 0, goal: q.goal) }

    private var canGo: Bool {
        switch step {
        case 1: return !q.sex.isEmpty
        case 2: return (Int(ageText) ?? 0) >= 10 && (Int(ageText) ?? 0) <= 100
        case 3: return weight >= 30 && weight <= 300 && (Fmt.parse(heightText) ?? 0) >= 100 && (Fmt.parse(heightText) ?? 0) <= 250
        case 4: return !q.goal.isEmpty
        case 5: return !q.level.isEmpty
        case 6: return q.weekDays.count >= 2 && q.weekDays.count <= 6
        default: return true
        }
    }

    private var daysTitle: String {
        let n = q.weekDays.count
        if n == 0 { return tr("Дни не выбраны", "Days not selected") }
        return String(n) + " " + Fmt.plural(n, tr("день", "day"), tr("дня", "days"), tr("дней", "days")) + tr(" в неделю", " per week")
    }

    private var daysHint: String {
        let n = q.weekDays.count
        var t: String
        switch n {
        case 0, 1: t = tr("Выбери хотя бы 2 дня.", "Pick at least two days.")
        case 2: t = tr("2 дня — всё тело за тренировку. Отлично для старта или плотного графика.", "Two days allow for two full-body workouts.")
        case 3: t = tr("3 дня — классика: всё тело или верх/низ. Хватит для уверенного роста.", "Three days suit a full-body or upper/lower program.")
        case 4: t = tr("4 дня — верх/низ ×2. Каждая мышца дважды в неделю.", "Four days let you train upper and lower body twice each.")
        case 5: t = tr("5 дней — сплит или верх/низ + слабые места. Нужен хороший сон.", "Five days allow for a split or an upper/lower plan with extra work on weak points.")
        case 6: t = tr("6 дней — тяни/толкай/ноги ×2. Для опытных, нужен отличный сон и еда.", "Six days suit experienced lifters doing two push/pull/legs cycles. Prioritize sleep and nutrition.")
        default: t = tr("Больше 6 дней — оставь хотя бы день отдыха.", "Keep at least one rest day.")
        }
        let sorted = q.weekDays.sorted()
        var streak = 1
        var best = 1
        if sorted.count > 1 {
            for k in 1..<sorted.count {
                if sorted[k] == sorted[k - 1] + 1 {
                    streak += 1
                    best = max(best, streak)
                } else {
                    streak = 1
                }
            }
        }
        if best >= 3 && n <= 4 { t += tr(" Подряд три дня и больше — тяжело восстанавливаться, лучше чередовать с отдыхом.", " Training three or more days in a row can limit recovery. Try alternating with rest days.") }
        return t
    }

    private func toggleDay(_ i: Int) {
        if let k = q.weekDays.firstIndex(of: i) {
            Haptic.tap()
            Motion.run(Motion.bouncy) { _ = q.weekDays.remove(at: k) }
        } else {
            guard q.weekDays.count < 6 else {
                Haptic.error()
                return
            }
            Haptic.tap()
            Motion.run(Motion.bouncy) {
                q.weekDays.append(i)
                q.weekDays.sort()
            }
        }
        q.days = max(2, min(6, q.weekDays.count))
    }

    private func adopted() {
        finishProfile()
        if let f = onFinish {
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 700_000_000)
                f()
            }
        }
    }

    private func next() {
        guard canGo else {
            Haptic.error()
            return
        }
        if step < steps - 1 {
            Haptic.tap()
            forward = true
            Motion.run(Motion.spring) { step += 1 }
            return
        }
        q.days = max(2, min(6, q.weekDays.count))
        q.age = Int(ageText) ?? 0
        q.weight = weight
        q.height = Fmt.parse(heightText) ?? 0
        if !q.customPerKg { q.perKg = recommended }
        loading = true
        Task { @MainActor in
            await Task.yield()
            let r = Generator.generate(q)
            Motion.run(Motion.spring) {
                results = r
                loading = false
            }
            Haptic.done()
        }
    }

    private func prefill() {
        guard !prefilled else { return }
        prefilled = true
        q.name = store.userName
        q.sex = store.sex
        if store.age > 0 { ageText = String(store.age) }
        if store.bodyWeight > 0 { weightText = Fmt.show(store.bodyWeight) }
        if store.height > 0 { heightText = Fmt.show(store.height) }
        q.goal = store.goal
        q.level = store.level
        q.days = max(2, min(6, store.activeProgram?.daysPerWeek ?? 3))
        var wd: [Int] = []
        if let p = store.activeProgram, !store.programsAreDefault {
            wd = (0..<7).filter { !p.days[$0].isRest }
        }
        if wd.count < 2 || wd.count > 6 { wd = Generator.schedule(q.days) }
        q.weekDays = wd
        q.customPerKg = store.customPerKg
        q.perKg = store.proteinPerKg
    }

    // анкета сохраняется в профиль, когда программа выбрана
    private func finishProfile() {
        store.setProfile([
            ("name", q.name),
            ("sex", q.sex),
            ("age", String(q.age)),
            ("height", Fmt.file(q.height)),
            ("goal", q.goal),
            ("level", q.level),
            ("proteinPerKg", Fmt.file(q.perKg)),
            ("customPerKg", q.customPerKg ? "1" : "0")
        ])
        if q.weight > 0 { store.setBodyWeight(q.weight) }
    }
}
