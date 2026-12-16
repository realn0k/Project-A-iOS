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

    private let steps = 8

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if results.isEmpty {
                    ProgressView(value: Double(step + 1), total: Double(steps))
                        .tint(Color.accentColor)
                        .padding(.horizontal, 20)
                        .padding(.top, 8)
                    ScrollView {
                        VStack(alignment: .leading, spacing: 18) {
                            Caption("Шаг \(step + 1) из \(steps)")
                            stepContent
                        }
                        .padding(20)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    bottomBar
                } else {
                    resultList
                }
            }
            .background(Color.appBackground.ignoresSafeArea())
            .navigationTitle(results.isEmpty ? "Подбор программы" : "Твои варианты")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Закрыть") { dismiss() }
                }
            }
            .onAppear(perform: prefill)
            .overlay {
                if loading {
                    VStack(spacing: 14) {
                        ProgressView().scaleEffect(1.4)
                        Text("Подбираю упражнения и объём…").font(.headline)
                    }
                    .padding(28)
                    .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.cardHigh))
                }
            }
            .navigationDestination(item: $preview) { p in
                ProgramDetailView(program: p, fromCatalog: true, onAdopt: { finishProfile() })
            }
        }
    }

    // MARK: шаги

    @ViewBuilder
    private var stepContent: some View {
        switch step {
        case 0:
            title("Как тебя зовут?", "Имя будет в названии программы.")
            field("Имя", text: $q.name, keyboard: .default)
        case 1:
            title("Пол", "Чтобы точнее посчитать нормы и подобрать акценты.")
            options([("m", "Мужской", "figure.stand"), ("f", "Женский", "figure.stand.dress")], selection: $q.sex)
        case 2:
            title("Сколько тебе лет?", "Для новичков постарше и подростков — щадящие варианты.")
            field("Возраст", text: $ageText, keyboard: .numberPad)
        case 3:
            title("Вес и рост", "Нужны для нормы белка и калорий.")
            field("Вес, кг", text: $weightText, keyboard: .decimalPad)
            field("Рост, см", text: $heightText, keyboard: .decimalPad)
        case 4:
            title("Какая цель?", "")
            options([("mass", "Набрать мышечную массу", "figure.strengthtraining.traditional"),
                     ("strength", "Стать сильнее", "scalemass.fill"),
                     ("fat", "Похудеть", "flame.fill"),
                     ("tone", "Форма и здоровье", "heart.fill")], selection: $q.goal)
        case 5:
            title("Опыт в зале", "")
            options([("beginner", "Новичок — меньше года", "1.circle.fill"),
                     ("intermediate", "Средний — 1–3 года", "2.circle.fill"),
                     ("advanced", "Опытный — больше 3 лет", "3.circle.fill")], selection: $q.level)
        case 6:
            title("Сколько дней в неделю?", "Столько тренировок реально выдержать стабильно.")
            HStack(spacing: 10) {
                ForEach(2...6, id: \.self) { n in
                    Button {
                        Haptic.tap()
                        q.days = n
                    } label: {
                        Text("\(n)")
                            .font(.system(size: 24, weight: .bold, design: .rounded))
                            .frame(maxWidth: .infinity)
                            .frame(height: 64)
                            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(q.days == n ? Color.accentColor : Color.card))
                            .foregroundStyle(q.days == n ? Color.white : Color.primary)
                    }
                    .buttonStyle(.plain)
                }
            }
        default:
            title("Белок", proteinHint)
            Toggle("Своё значение", isOn: $q.customPerKg)
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.card))
            if q.customPerKg {
                Stepper(value: $q.perKg, in: 1.0...3.0, step: 0.1) {
                    Text(Fmt.show(q.perKg) + " г/кг")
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
                    withAnimation { step -= 1 }
                } label: {
                    Text("Назад")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.cardHigh))
                }
                .buttonStyle(.plain)
            }
            Button(action: next) {
                Text(step == steps - 1 ? "Подобрать" : "Далее")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(canGo ? Color.accentColor : Color.cardHigh))
                    .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
    }

    // MARK: результат

    private var resultList: some View {
        List {
            Section {
                Text("Три варианта под цель «\(Names.goal(q.goal).lowercased())», \(q.days) " + Fmt.plural(q.days, "день", "дня", "дней") + " в неделю. Открой любой, посмотри дни и оценку и выбери.")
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
                Button("Пройти заново") {
                    results = []
                    step = 0
                }
            }
        }
        .themedList()
    }

    // MARK: логика

    private var weight: Double { Fmt.parse(weightText) ?? 0 }

    private var proteinHint: String {
        var t = "Рекомендация для тебя: " + Fmt.show(recommended) + " г на 1 кг веса"
        if weight > 0 { t += " = " + Fmt.whole(recommended * weight) + " г в день" }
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
        default: return true
        }
    }

    private func next() {
        guard canGo else {
            Haptic.error()
            return
        }
        if step < steps - 1 {
            withAnimation { step += 1 }
            return
        }
        q.age = Int(ageText) ?? 0
        q.weight = weight
        q.height = Fmt.parse(heightText) ?? 0
        if !q.customPerKg { q.perKg = recommended }
        loading = true
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 900_000_000)
            results = Generator.generate(q)
            loading = false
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
