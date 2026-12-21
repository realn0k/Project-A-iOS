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
                        Text(tr("Добавки", "Supplements")).font(.system(size: 30, weight: .bold))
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
                    .accessibilityLabel(tr("Добавить добавку", "Add supplement"))
                }
                DateBar(date: $date)

                if store.supplements.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Image(systemName: "pills.fill").font(.system(size: 30)).foregroundStyle(Color.accentColor)
                        Text(tr("Добавки и спортпит", "Added and sports")).font(.title3.bold())
                        Text(tr("Креатин, протеин, витамины — с дозой, временем, курсом и загрузкой. Напомню, когда пора принять, а протеин и гейнер засчитаю в питание.", "Creatine, protein, vitamins, with doses, time, direction and download, I'll remind you when it's time to take it, and I'll count protein and geine."))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Button {
                            showCatalog = true
                        } label: {
                            Text(tr("Добавить", "Add")).font(.headline)
                        }
                    }
                    .card(18)
                } else {
                    if counts.total > 0 {
                        HStack(spacing: 12) {
                            ProgressView(value: Double(counts.done), total: Double(max(1, counts.total)))
                                .tint(counts.done >= counts.total ? Color.okGreen : Color.accentColor)
                            Text(tr("\(counts.done) из \(counts.total)","\(counts.done) of \(counts.total)"))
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
                        Caption(tr("Не в этот день", "Not on this day.")).padding(.top, 4)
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
        return plan.times.count == 1 ? tr("Принял", "Taken") : tr("\(i + 1)-й","No. \(i + 1)")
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
                        Label(tr("Своя добавка", "Custom supplement"), systemImage: "square.and.pencil").font(.headline)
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
                                    Text(Supplement.doseText(s.dose, s.unit) + " · " + (s.mode == "day" ? tr("за день", "day") : s.times.joined(separator: ", ")) + " · " + s.daysText)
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
                    Text(tr("Каталог", "Catalog"))
                } footer: {
                    Text(tr("Дозы — типичные ориентиры, не назначение врача. После выбора всё можно поменять.", "Doses are typical guidelines, not appointments, but you can change things after you choose."))
                }
            }
            .themedList()
            .navigationTitle(tr("Добавить", "Add"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("Закрыть", "Close")) { dismiss() }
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
                        TextField(tr("Название", "Name"), text: $s.name).font(.title3.weight(.semibold))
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

                Section(tr("Доза", "Dose")) {
                    HStack {
                        TextField(tr("Доза", "Dose"), text: $doseText).keyboardType(.decimalPad)
                        Picker("", selection: $s.unit) {
                            ForEach(Supplement.units, id: \.self) { Text(localizedContent($0)).tag($0) }
                        }
                        .labelsHidden()
                    }
                }

                Section {
                    Picker(tr("Когда", "When"), selection: $s.mode) {
                        Text(tr("В своё время", "In due course")).tag("time")
                        Text(tr("За день", "Day")).tag("day")
                    }
                    .pickerStyle(.segmented)
                    Stepper(value: timesCount, in: 1...6) {
                        Text(Supplement.timesPerDay(s.times.count))
                    }
                    if s.mode == "time" {
                        ForEach(s.times.indices, id: \.self) { i in
                            DatePicker(tr("Приём \(i + 1)","Dose \(i + 1)"), selection: timeBinding(i), displayedComponents: .hourAndMinute)
                        }
                    } else {
                        DatePicker(tr("Напомнить, если не отмечено к", "Remind if not marked"), selection: remindAtBinding, displayedComponents: .hourAndMinute)
                    }
                } header: {
                    Text(tr("Время", "Time"))
                } footer: {
                    Text(s.mode == "time" ? tr("Напомню в каждое время приёма.", "I'll remind you every time I see you.") : tr("Пить можно в любое время дня — напомню вечером, если не отмечено.", "You can drink at any time of the day — I'll remind you tonight if you don't have a drink."))
                }

                Section(tr("Дни", "Days")) {
                    Picker(tr("Принимать", "Take for"), selection: $s.days) {
                        Text(tr("Каждый день", "Every day")).tag("all")
                        Text(tr("Дни тренировок", "Training days")).tag("training")
                        Text(tr("Дни отдыха", "Rest days")).tag("rest")
                        Text(tr("Выбрать дни", "Select Days")).tag("custom")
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
                    DatePicker(tr("Начало", "Start"), selection: startBinding, displayedComponents: .date)
                    Stepper(value: $s.courseWeeks, in: 0...52) {
                        Text(weeksLabel(tr("Курс", "Course"), s.courseWeeks, zero: tr("Курс: постоянно", "Course: ongoing")))
                    }
                    if s.courseWeeks > 0 {
                        Stepper(value: $s.breakWeeks, in: 0...26) {
                            Text(weeksLabel(tr("Перерыв", "Break"), s.breakWeeks, zero: tr("Без повтора", "Once")))
                        }
                    }
                } header: {
                    Text(tr("Курс", "Course"))
                } footer: {
                    Text(tr("С перерывом курс повторяется по кругу.", "The course is repeated in a circular with the break."))
                }

                Section {
                    Stepper(value: $s.loadDays, in: 0...30) {
                        Text(loadLabel)
                    }
                    if s.loadDays > 0 {
                        HStack {
                            Text(tr("Доза на загрузке", "Loading dose"))
                            Spacer()
                            TextField("0", text: $loadDoseText).keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 80)
                            Text(localizedContent(s.unit)).foregroundStyle(.secondary)
                        }
                        Stepper(value: $s.loadTimes, in: 1...6) {
                            Text(tr("Приёмов в день: \(s.loadTimes)","Doses per day: \(s.loadTimes)"))
                        }
                    }
                } header: {
                    Text(tr("Загрузка в начале курса", "Loading at the beginning of course"))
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
                    Text(tr("Состав одного приёма", "Composition of one reception"))
                } footer: {
                    Text(tr("Для протеина, гейнера и т. п. — засчитается во вкладке «Питание», когда отметишь приём.", "For protein, a hyner, etc., it will be recorded in the Nutrition tab when you mark the reception."))
                }

                Section {
                    Toggle(tr("Напоминать", "Remind"), isOn: $s.remind)
                    Toggle(tr("Принимаю сейчас", "Currently taking"), isOn: $s.active)
                    TextField(tr("Заметка", "Note"), text: $s.note, axis: .vertical)
                }

                if !isNew {
                    Section {
                        Button(tr("Удалить добавку", "Delete supplement"), role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .themedList()
            .navigationTitle(isNew ? tr("Новая добавка", "New supplement") : s.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("Отмена", "Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Сохранить", "Save")) { save() }.bold()
                }
            }
            .onAppear(perform: fill)
            .confirmationDialog(tr("Удалить «\(s.name)»?","Delete “\(s.name)”?"), isPresented: $confirmDelete, titleVisibility: .visible) {
                Button(tr("Удалить", "Delete"), role: .destructive) {
                    store.removeSupplement(s.id)
                    dismiss()
                }
                Button(tr("Отмена", "Cancel"), role: .cancel) {}
            }
        }
    }

    private func weeksLabel(_ title: String, _ n: Int, zero: String) -> String {
        if n == 0 { return zero }
        return title + ": " + String(n) + " " + Fmt.plural(n, tr("неделя", "week"), tr("недели", "Weeks"), tr("недель", "Weeks"))
    }

    private var loadLabel: String {
        if s.loadDays == 0 { return tr("Без загрузки", "No loading phase") }
        return tr("Загрузка: ", "Loading: ") + String(s.loadDays) + " " + Fmt.plural(s.loadDays, tr("день", "day"), tr("дня", "days"), tr("дней", "days"))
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
