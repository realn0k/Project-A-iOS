import SwiftUI

struct SuppRow: Identifiable {
    let supp: Supplement
    let plan: SuppPlan
    var id: String { supp.id }
}

struct SuppSheet: Identifiable {
    let id = UUID()
    let supp: Supplement
    let isNew: Bool
}

// Добавки на день: что принять и когда, отметки «принял» (как на компьютере)
struct SupplementsView: View {
    @EnvironmentObject var store: DataStore
    @State private var date = Days.today
    @State private var editing: SuppSheet? = nil
    @State private var showCatalog = false

    var body: some View {
        let rows = store.supplements.map { SuppRow(supp: $0, plan: store.planFor($0, date)) }
        let scheduled = rows.filter { $0.plan.scheduled }
        let skipped = rows.filter { !$0.plan.scheduled }
        let counts = store.suppDayCounts(date)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 2) {
                        Caption(Days.title(date))
                        Text("Добавки").font(.system(size: 30, weight: .bold))
                    }
                    Spacer()
                    Button {
                        showCatalog = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 20, weight: .semibold))
                            .frame(width: 46, height: 46)
                            .background(Circle().fill(Color.card))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Добавить добавку")
                }
                DateBar(date: $date)

                if store.supplements.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Image(systemName: "pills.fill").font(.system(size: 30)).foregroundStyle(Color.accentColor)
                        Text("Добавки и спортпит").font(.title3.bold())
                        Text("Креатин, протеин, витамины — с дозой, временем, курсом и загрузкой. Напомню, когда пора принять, а протеин и гейнер засчитаю в питание.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Button {
                            showCatalog = true
                        } label: {
                            Text("Добавить").font(.headline)
                        }
                    }
                    .card(18)
                } else {
                    if counts.total > 0 {
                        HStack(spacing: 12) {
                            ProgressView(value: Double(counts.done), total: Double(max(1, counts.total)))
                                .tint(counts.done >= counts.total ? Color.okGreen : Color.accentColor)
                            Text("\(counts.done) из \(counts.total)")
                                .font(.subheadline.weight(.semibold).monospacedDigit())
                                .foregroundStyle(counts.done >= counts.total ? Color.okGreen : Color.secondary)
                        }
                        .card(14)
                    }
                    ForEach(scheduled) { row in
                        SuppCard(supp: row.supp, plan: row.plan, date: date) {
                            editing = SuppSheet(supp: row.supp, isNew: false)
                        }
                    }
                    if !skipped.isEmpty {
                        Caption("Не в этот день").padding(.top, 4)
                        ForEach(skipped) { row in
                            Button {
                                editing = SuppSheet(supp: row.supp, isNew: false)
                            } label: {
                                HStack(spacing: 12) {
                                    SuppIcon(supp: row.supp, size: 34).opacity(0.6)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(row.supp.name).font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary)
                                        Text(row.plan.reason).font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.secondary)
                                }
                                .padding(12)
                                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.card.opacity(0.7)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    SupplementsYearCard(date: $date)
                        .padding(.top, 4)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 130)
        }
        .background(AppBackground())
        .sheet(item: $editing) { s in
            SupplementEditor(supp: s.supp, isNew: s.isNew)
                .environmentObject(store)
        }
        .sheet(isPresented: $showCatalog) {
            SuppCatalogSheet { s in
                showCatalog = false
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 450_000_000)
                    editing = SuppSheet(supp: s, isNew: true)
                }
            }
            .environmentObject(store)
        }
    }
}

struct SuppIcon: View {
    let supp: Supplement
    var size: CGFloat = 44

    var body: some View {
        Image(systemName: Supplement.symbol(supp.icon))
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.3, style: .continuous).fill(supp.tint.gradient))
    }
}

struct SuppCard: View {
    @EnvironmentObject var store: DataStore
    let supp: Supplement
    let plan: SuppPlan
    let date: Date
    let open: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button(action: open) {
                HStack(spacing: 12) {
                    SuppIcon(supp: supp)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(supp.name).font(.headline).foregroundStyle(Color.primary)
                        Text(Supplement.doseText(plan.dose, supp.unit) + " · " + plan.scheduleText)
                            .font(.subheadline)
                            .foregroundStyle(plan.loading ? Color.warnOrange : Color.secondary)
                        if !plan.info.isEmpty {
                            Text(plan.info).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.plain)

            HStack(spacing: 8) {
                ForEach(plan.times.indices, id: \.self) { i in
                    let taken = store.isTaken(date, supp.id, i)
                    Button {
                        guard date <= Days.today else {
                            Haptic.error()
                            return
                        }
                        store.setTaken(date, supp.id, i, !taken)
                        Haptic.done()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: taken ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 17, weight: .semibold))
                            Text(doseLabel(i))
                                .font(.system(size: 14, weight: .semibold).monospacedDigit())
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(taken ? Color.okGreen.opacity(0.22) : Color.cardHigh))
                        .foregroundStyle(taken ? Color.okGreen : Color.primary)
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 0)
            }
        }
        .card(14)
    }

    private func doseLabel(_ i: Int) -> String {
        if !plan.anyTime { return i < plan.times.count ? plan.times[i] : "" }
        return plan.times.count == 1 ? "Принял" : "\(i + 1)-й"
    }
}

// Каталог: распространённые добавки с типичными дозами + своя
struct SuppCatalogSheet: View {
    @Environment(\.dismiss) private var dismiss
    let pick: (Supplement) -> Void

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        var s = Supplement()
                        s.unit = "капс."
                        pick(s)
                    } label: {
                        Label("Своя добавка", systemImage: "square.and.pencil").font(.headline)
                    }
                }
                Section {
                    ForEach(Array(SuppCatalog.all.enumerated()), id: \.offset) { _, s in
                        Button {
                            pick(s)
                        } label: {
                            HStack(alignment: .top, spacing: 12) {
                                SuppIcon(supp: s, size: 38)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(s.name).font(.headline).foregroundStyle(Color.primary)
                                    Text(Supplement.doseText(s.dose, s.unit) + " · " + (s.mode == "day" ? "за день" : s.times.joined(separator: ", ")) + " · " + s.daysText)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    if !s.note.isEmpty {
                                        Text(s.note).font(.caption).foregroundStyle(.secondary).lineLimit(3)
                                    }
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                } header: {
                    Text("Каталог")
                } footer: {
                    Text("Дозы — типичные ориентиры, не назначение врача. После выбора всё можно поменять.")
                }
            }
            .themedList()
            .navigationTitle("Добавить")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Закрыть") { dismiss() }
                }
            }
        }
    }
}

// Настройка добавки: доза, время, дни, курс, загрузка, состав, напоминание
struct SupplementEditor: View {
    @EnvironmentObject var store: DataStore
    @Environment(\.dismiss) private var dismiss
    @State private var s: Supplement
    let isNew: Bool
    @State private var doseText = ""
    @State private var loadDoseText = ""
    @State private var nutrText = Array(repeating: "", count: Nutr.count)
    @State private var confirmDelete = false

    init(supp: Supplement, isNew: Bool) {
        _s = State(initialValue: supp)
        self.isNew = isNew
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        SuppIcon(supp: s, size: 52)
                        TextField("Название", text: $s.name).font(.title3.weight(.semibold))
                    }
                    .padding(.vertical, 4)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 8) {
                        ForEach(Supplement.iconKeys, id: \.self) { k in
                            Button {
                                s.icon = k
                            } label: {
                                Image(systemName: Supplement.symbol(k))
                                    .font(.system(size: 15))
                                    .frame(width: 32, height: 32)
                                    .background(Circle().fill(s.icon == k ? s.tint : Color.cardHigh))
                                    .foregroundStyle(Color.white)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(Supplement.colorChoices, id: \.self) { c in
                                Button {
                                    s.color = c
                                } label: {
                                    Circle()
                                        .fill(Color(hexString: c))
                                        .frame(width: 28, height: 28)
                                        .overlay(Circle().strokeBorder(Color.white, lineWidth: s.color == c ? 3 : 0))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }

                Section("Доза") {
                    HStack {
                        TextField("Доза", text: $doseText).keyboardType(.decimalPad)
                        Picker("", selection: $s.unit) {
                            ForEach(Supplement.units, id: \.self) { Text($0).tag($0) }
                        }
                        .labelsHidden()
                    }
                }

                Section {
                    Picker("Когда", selection: $s.mode) {
                        Text("В своё время").tag("time")
                        Text("За день").tag("day")
                    }
                    .pickerStyle(.segmented)
                    Stepper(value: timesCount, in: 1...6) {
                        Text(Supplement.timesPerDay(s.times.count))
                    }
                    if s.mode == "time" {
                        ForEach(s.times.indices, id: \.self) { i in
                            DatePicker("Приём \(i + 1)", selection: timeBinding(i), displayedComponents: .hourAndMinute)
                        }
                    } else {
                        DatePicker("Напомнить, если не отмечено к", selection: remindAtBinding, displayedComponents: .hourAndMinute)
                    }
                } header: {
                    Text("Время")
                } footer: {
                    Text(s.mode == "time" ? "Напомню в каждое время приёма." : "Пить можно в любое время дня — напомню вечером, если не отмечено.")
                }

                Section("Дни") {
                    Picker("Принимать", selection: $s.days) {
                        Text("Каждый день").tag("all")
                        Text("Дни тренировок").tag("training")
                        Text("Дни отдыха").tag("rest")
                        Text("Выбрать дни").tag("custom")
                    }
                    if s.days == "custom" {
                        HStack(spacing: 6) {
                            ForEach(0..<7, id: \.self) { i in
                                let on = s.weekMask & (1 << i) != 0
                                Button {
                                    s.weekMask ^= (1 << i)
                                    if s.weekMask == 0 { s.weekMask = 1 << i }
                                } label: {
                                    Text(Days.short[i])
                                        .font(.footnote.weight(.semibold))
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 34)
                                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(on ? Color.accentColor : Color.cardHigh))
                                        .foregroundStyle(on ? Color.white : Color.primary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                Section {
                    DatePicker("Начало", selection: startBinding, displayedComponents: .date)
                    Stepper(value: $s.courseWeeks, in: 0...52) {
                        Text(weeksLabel("Курс", s.courseWeeks, zero: "Курс: постоянно"))
                    }
                    if s.courseWeeks > 0 {
                        Stepper(value: $s.breakWeeks, in: 0...26) {
                            Text(weeksLabel("Перерыв", s.breakWeeks, zero: "Без повтора"))
                        }
                    }
                } header: {
                    Text("Курс")
                } footer: {
                    Text("С перерывом курс повторяется по кругу.")
                }

                Section {
                    Stepper(value: $s.loadDays, in: 0...30) {
                        Text(loadLabel)
                    }
                    if s.loadDays > 0 {
                        HStack {
                            Text("Доза на загрузке")
                            Spacer()
                            TextField("0", text: $loadDoseText).keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 80)
                            Text(s.unit).foregroundStyle(.secondary)
                        }
                        Stepper(value: $s.loadTimes, in: 1...6) {
                            Text("Приёмов в день: \(s.loadTimes)")
                        }
                    }
                } header: {
                    Text("Загрузка в начале курса")
                }

                Section {
                    ForEach(0..<Nutr.count, id: \.self) { n in
                        HStack {
                            Text(Nutr.titles[n])
                            Spacer()
                            TextField("0", text: nutrBinding(n)).keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 80)
                            Text(Nutr.units[n]).foregroundStyle(.secondary).frame(width: 36, alignment: .leading)
                        }
                    }
                } header: {
                    Text("Состав одного приёма")
                } footer: {
                    Text("Для протеина, гейнера и т. п. — засчитается во вкладке «Питание», когда отметишь приём.")
                }

                Section {
                    Toggle("Напоминать", isOn: $s.remind)
                    Toggle("Принимаю сейчас", isOn: $s.active)
                    TextField("Заметка", text: $s.note, axis: .vertical)
                }

                if !isNew {
                    Section {
                        Button("Удалить добавку", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .themedList()
            .navigationTitle(isNew ? "Новая добавка" : s.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") { save() }.bold()
                }
            }
            .onAppear(perform: fill)
            .confirmationDialog("Удалить «\(s.name)»?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Удалить", role: .destructive) {
                    store.removeSupplement(s.id)
                    dismiss()
                }
                Button("Отмена", role: .cancel) {}
            }
        }
    }

    private func weeksLabel(_ title: String, _ n: Int, zero: String) -> String {
        if n == 0 { return zero }
        return title + ": " + String(n) + " " + Fmt.plural(n, "неделя", "недели", "недель")
    }

    private var loadLabel: String {
        if s.loadDays == 0 { return "Без загрузки" }
        return "Загрузка: " + String(s.loadDays) + " " + Fmt.plural(s.loadDays, "день", "дня", "дней")
    }

    private var timesCount: Binding<Int> {
        Binding(get: { s.times.count }, set: { n in
            let n2 = max(1, min(6, n))
            if n2 > s.times.count {
                let defaults = DataStore.defaultTimes(n2)
                var list = s.times
                for t in defaults where list.count < n2 && !list.contains(t) { list.append(t) }
                while list.count < n2 { list.append("12:00") }
                s.times = list.sorted()
            } else {
                s.times = Array(s.times.prefix(n2))
            }
        })
    }

    private func timeBinding(_ i: Int) -> Binding<Date> {
        Binding(get: { i < s.times.count ? Days.timeDate(s.times[i]) : Days.today },
                set: { if i < s.times.count { s.times[i] = Days.timeString($0) } })
    }

    private var remindAtBinding: Binding<Date> {
        Binding(get: { Days.timeDate(s.remindAt) }, set: { s.remindAt = Days.timeString($0) })
    }

    private var startBinding: Binding<Date> {
        Binding(get: { Days.date(s.start) ?? Days.today }, set: { s.start = Days.key($0) })
    }

    private func nutrBinding(_ n: Int) -> Binding<String> {
        Binding(get: { nutrText[n] }, set: { nutrText[n] = $0 })
    }

    private func fill() {
        doseText = Fmt.show2(s.dose)
        loadDoseText = s.loadDose > 0 ? Fmt.show2(s.loadDose) : ""
        if s.loadTimes == 0 { s.loadTimes = max(1, s.times.count) }
        nutrText = s.nutr.map { $0 > 0 ? Fmt.show($0) : "" }
    }

    private func save() {
        guard !s.name.trimmingCharacters(in: .whitespaces).isEmpty, let d = Fmt.parse(doseText), d > 0 else {
            Haptic.error()
            return
        }
        s.name = s.name.trimmingCharacters(in: .whitespaces)
        s.dose = d
        s.loadDose = Fmt.parse(loadDoseText) ?? 0
        if s.loadDays == 0 { s.loadDose = 0 }
        if s.loadDose <= 0 { s.loadDays = 0 }
        s.nutr = (0..<Nutr.count).map { max(0, Fmt.parse(nutrText[$0]) ?? 0) }
        s.times = s.times.sorted()
        store.upsertSupplement(s)
        Haptic.done()
        dismiss()
    }
}
