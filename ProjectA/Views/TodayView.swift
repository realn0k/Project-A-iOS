import SwiftUI

struct SheetEx: Identifiable {
    let id = UUID()
    let ex: PlanExercise
    let date: Date
}

struct TodayView: View {
    @EnvironmentObject var store: DataStore
    @EnvironmentObject var rest: RestTimer
    var openSync: () -> Void

    @State private var day = Days.dow(Date())
    @State private var logSheet: SheetEx? = nil
    @State private var detail: SheetEx? = nil
    @State private var showSession = false
    @State private var showPrograms = false
    @State private var showWizard = false
    @State private var editDay: PlanDay? = nil
    @AppStorage("welcome.hidden") private var welcomeHidden = false
    @AppStorage("askLog") private var askLog = true
    @AppStorage("rest.auto") private var restAuto = false

    private var weekStart: Date { Days.weekStart(Date()) }
    private var date: Date { Days.add(weekStart, day) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                if store.programsAreDefault && !store.everSynced && !welcomeHidden {
                    welcomeCard
                }
                weekStrip
                dayHeader
                dayContent
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 130)
        }
        .background(Color.appBackground.ignoresSafeArea())
        .sheet(item: $logSheet) { s in
            LogSheet(ex: s.ex, date: s.date)
                .presentationDetents([.medium])
                .environmentObject(store)
        }
        .sheet(item: $detail) { s in
            ExerciseSheet(ex: s.ex, date: s.date)
                .environmentObject(store)
        }
        .sheet(isPresented: $showSession) {
            SessionSheet(date: date)
                .environmentObject(store)
        }
        .sheet(isPresented: $showPrograms) {
            ProgramsView()
                .environmentObject(store)
        }
        .sheet(isPresented: $showWizard) {
            WizardView()
                .environmentObject(store)
        }
        .sheet(item: $editDay) { d in
            QuickDayEditor(day: d, programId: store.activeProgram?.id ?? "")
                .environmentObject(store)
        }
    }

    // MARK: шапка

    private var header: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 2) {
                Caption("\(Days.full[Days.dow(Date())]), \(Days.dateShort(Date()))")
                Text(store.programName)
                    .font(.system(size: 30, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Spacer()
            Button {
                Haptic.tap()
                showPrograms = true
            } label: {
                Image(systemName: "square.stack.3d.up.fill")
                    .font(.system(size: 19, weight: .semibold))
                    .frame(width: 46, height: 46)
                    .background(Circle().fill(Color.card))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Программы")
            Button {
                Haptic.tap()
                rest.toggle()
            } label: {
                Image(systemName: rest.running ? "timer.circle.fill" : "timer")
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundStyle(rest.running ? Color.accentColor : Color.primary)
                    .frame(width: 46, height: 46)
                    .background(Circle().fill(Color.card))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Таймер отдыха")
        }
    }

    private var welcomeCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "sparkles")
                    .font(.system(size: 26))
                    .foregroundStyle(Color.accentColor)
                Spacer()
                Button {
                    withAnimation { welcomeHidden = true }
                } label: {
                    Image(systemName: "xmark").font(.footnote.weight(.bold)).foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            Text("Начнём").font(.title3.bold())
            Text("Сейчас стоит программа по умолчанию. Подбери свою под цель, выбери из каталога — или загрузи всё с компьютера.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                welcomeButton("Подобрать", "wand.and.stars") { showWizard = true }
                welcomeButton("Каталог", "books.vertical.fill") { showPrograms = true }
                welcomeButton("С компьютера", "desktopcomputer") { openSync() }
            }
            .padding(.top, 2)
        }
        .card(18)
    }

    private func welcomeButton(_ title: String, _ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 18, weight: .semibold))
                Text(title).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.cardHigh))
        }
        .buttonStyle(.plain)
    }

    // MARK: неделя

    private var weekStrip: some View {
        HStack(spacing: 6) {
            ForEach(0..<7, id: \.self) { i in
                let d = Days.add(weekStart, i)
                let list = store.sessionExercises(d)
                let done = store.doneCount(d, list)
                let allDone = done > 0 && done >= list.count
                let selected = i == day
                Button {
                    Haptic.tap()
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { day = i }
                } label: {
                    VStack(spacing: 3) {
                        Circle()
                            .fill(selected ? Color.white : Color.accentColor)
                            .frame(width: 5, height: 5)
                            .opacity(d == Days.today ? 1 : 0)
                        Text(Days.short[i])
                            .font(.system(size: 15, weight: .semibold))
                        Text(verbatim: allDone ? "✓" : (list.isEmpty ? "–" : "•"))
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(selected ? Color.white.opacity(0.85) : (allDone ? Color.okGreen : (store.isMoved(d) ? Color.warnOrange : Color.secondary)))
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 58)
                    .background(
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .fill(selected ? Color.accentColor : Color.card)
                    )
                    .foregroundStyle(selected ? Color.white : Color.primary)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: день

    private var dayHeader: some View {
        let title = store.sessionTitle(date)
        let list = store.sessionExercises(date)
        let done = store.doneCount(date, list)
        let planned = store.planDay(day)
        return VStack(alignment: .leading, spacing: 6) {
            Caption("День \(day + 1) · \(Days.full[day]) · " + (date == Days.today ? "сегодня" : Days.dateShort(date)))
            Text(title.focus)
                .font(.system(size: 26, weight: .bold))
                .fixedSize(horizontal: false, vertical: true)
            if store.isMoved(date) {
                Text("По плану было: " + (planned.isRest ? "отдых" : planned.focus.lowercased()) + " · изменено")
                    .font(.footnote)
                    .foregroundStyle(Color.warnOrange)
            }
            HStack(spacing: 10) {
                Button {
                    Haptic.tap()
                    showSession = true
                } label: {
                    Label(date <= Days.today ? "Что было на самом деле" : "Поменять тренировку", systemImage: "arrow.left.arrow.right")
                        .font(.system(size: 14, weight: .semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(Color.cardHigh))
                }
                .buttonStyle(.plain)
                Button {
                    Haptic.tap()
                    editDay = store.planDay(day)
                } label: {
                    Image(systemName: "pencil")
                        .font(.system(size: 14, weight: .semibold))
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color.cardHigh))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Изменить день в программе")
                Spacer()
                if !list.isEmpty {
                    Text(progressText(done: done, total: list.count))
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(done >= list.count && date <= Days.today ? Color.okGreen : Color.secondary)
                }
            }
            .padding(.top, 2)
        }
    }

    private func progressText(done: Int, total: Int) -> String {
        if date > Days.today { return "отметить можно в этот день" }
        if done >= total { return "✓ всё выполнено" }
        return String(done) + " из " + String(total)
    }

    @ViewBuilder
    private var dayContent: some View {
        let list = store.sessionExercises(date)
        if list.isEmpty {
            HStack(alignment: .top, spacing: 16) {
                Image(systemName: "moon.zzz.fill")
                    .font(.system(size: 30))
                    .foregroundStyle(Color(hex: 0xFFD60A))
                VStack(alignment: .leading, spacing: 4) {
                    Text("День отдыха").font(.title3.bold())
                    Text("Мышцы растут во время восстановления: сон 7–9 часов, белок и вода. Тренировался всё же? Нажми «Что было на самом деле».")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .card(18)
        } else {
            VStack(spacing: 10) {
                ForEach(Array(list.enumerated()), id: \.offset) { i, ex in
                    exerciseRow(ex, number: i + 1)
                }
            }
            let notes = store.planDay(store.actualDay(date) >= 0 ? store.actualDay(date) : day).notes
            if !notes.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Caption("Заметки")
                    ForEach(Array(notes.enumerated()), id: \.offset) { _, n in
                        HStack(alignment: .top, spacing: 8) {
                            Text("•").foregroundStyle(Color.accentColor)
                            Text(n).font(.subheadline)
                        }
                    }
                }
                .card()
            }
        }
    }

    private func exerciseRow(_ ex: PlanExercise, number: Int) -> some View {
        let done = store.isDone(date, ex.id)
        let bw = store.exInfo(ex.id)?.bodyweight ?? false
        let target = date >= Days.today ? store.target(ex) : ProgressTarget()
        let last = store.lastWorking(ex.id)
        return HStack(alignment: .center, spacing: 12) {
            CheckCircle(number: number, done: done, enabled: date <= Days.today) {
                toggle(ex)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(store.exName(ex.id))
                    .font(.system(size: 16.5, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .opacity(done ? 0.7 : 1)
                Text("\(ex.sets) × \(ex.reps)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if target.has {
                    Text("Цель: \(target.text) · \(target.hint)")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(target.weightUp ? Color.warnOrange : Color.accentColor)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 4)
            if let last = last {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(store.formatSet(last, bodyweight: bw))
                        .font(.footnote.weight(.semibold))
                    Text("прошлый раз")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.card))
        .contentShape(Rectangle())
        .onTapGesture {
            detail = SheetEx(ex: ex, date: date)
        }
    }

    private func toggle(_ ex: PlanExercise) {
        guard date <= Days.today else {
            Haptic.error()
            return
        }
        let now = !store.isDone(date, ex.id)
        store.setDone(date, ex, now)
        Haptic.done()
        if now {
            if restAuto && date == Days.today { rest.start(RestTimer.seconds) }
            if askLog && store.needsLog(ex) { logSheet = SheetEx(ex: ex, date: date) }
        }
    }
}

// MARK: - Быстрая запись подхода после галочки

struct LogSheet: View {
    @EnvironmentObject var store: DataStore
    @Environment(\.dismiss) private var dismiss
    let ex: PlanExercise
    let date: Date

    @State private var weight = ""
    @State private var reps = ""
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            Form {
                let t = store.target(ex)
                if t.has {
                    Section {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Цель: \(t.text)")
                                .font(.headline)
                                .foregroundStyle(t.weightUp ? Color.warnOrange : Color.accentColor)
                            Text(t.hint).font(.subheadline).foregroundStyle(.secondary)
                            if let last = store.lastWorking(ex.id) {
                                Text("Прошлый раз: " + store.formatSet(last, bodyweight: bodyweight))
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                Section {
                    HStack {
                        Text(bodyweight ? "Доп. вес, кг" : "Вес, кг")
                        Spacer()
                        TextField(bodyweight ? "0" : "кг", text: $weight)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 110)
                    }
                    HStack {
                        Text("Повторений")
                        Spacer()
                        TextField("0", text: $reps)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 110)
                            .focused($focused)
                    }
                } header: {
                    Text("Лучший рабочий подход")
                } footer: {
                    Text("От него посчитаю цель на следующий раз: +1–2 повтора или +2,5–5 кг.")
                }
            }
            .navigationTitle(store.exName(ex.id))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Пропустить") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Записать") { save() }.bold()
                }
            }
            .onAppear(perform: prefill)
        }
    }

    private var bodyweight: Bool { store.exInfo(ex.id)?.bodyweight ?? false }

    private func prefill() {
        let t = store.target(ex)
        if t.has {
            weight = t.weight > 0 ? Fmt.show(t.weight) : ""
            reps = t.reps > 0 ? "\(t.reps)" : ""
        } else if let last = store.lastWorking(ex.id) {
            weight = last.weight > 0 ? Fmt.show(last.weight) : ""
        }
        if !reps.isEmpty { focused = false } else { focused = true }
    }

    private func save() {
        let w = weight.trimmingCharacters(in: .whitespaces).isEmpty ? 0 : (Fmt.parse(weight) ?? -1)
        guard let r = Int(reps.trimmingCharacters(in: .whitespaces)), r >= 1, r <= 100,
              w >= 0, w <= 1000, (w > 0 || bodyweight) else {
            Haptic.error()
            return
        }
        store.addRecord(ex.id, isMax: false, weight: w, reps: r, date: date)
        Haptic.done()
        dismiss()
    }
}

// MARK: - «Что было на самом деле»

struct SessionSheet: View {
    @EnvironmentObject var store: DataStore
    @Environment(\.dismiss) private var dismiss
    let date: Date

    private struct Option: Identifiable {
        let id: Int
        let title: String
        let sub: String
    }

    private var options: [Option] {
        var list: [Option] = []
        let dow = Days.dow(date)
        for i in 0..<7 {
            let d = store.planDay(i)
            if d.isRest { continue }
            list.append(Option(id: i, title: "\(Days.short[i]) · \(d.short)", sub: d.focus + (i == dow ? " — по плану" : "")))
        }
        list.append(Option(id: -2, title: "Отдых", sub: "не тренировался" + (store.planDay(dow).isRest ? " — по плану" : "")))
        return list
    }

    private var selected: Int {
        let a = store.actualDay(date)
        if a < 0 { return -2 }
        return store.planDay(a).isRest ? -2 : a
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(options) { o in
                        Button {
                            Haptic.tap()
                            store.setSessionDay(date, o.id)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(o.title).font(.body.weight(.semibold)).foregroundStyle(Color.primary)
                                    Text(o.sub).font(.footnote).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if o.id == selected {
                                    Image(systemName: "checkmark").font(.body.weight(.bold)).foregroundStyle(Color.accentColor)
                                }
                            }
                        }
                    }
                } header: {
                    Text("Какую тренировку делал")
                } footer: {
                    Text("Например, по плану были ноги, а сделал верх. Цели и прогресс пересчитаются.")
                }

                Section("Упражнения в этот день") {
                    let list = store.sessionExercises(date)
                    ForEach(Array(list.enumerated()), id: \.offset) { _, ex in
                        HStack {
                            Text(store.exName(ex.id))
                            Spacer()
                            Text("\(ex.sets) × \(ex.reps)").foregroundStyle(.secondary).font(.subheadline)
                        }
                    }
                    .onDelete { offsets in
                        let current = store.sessionExercises(date)
                        for o in offsets where o < current.count { store.removeFromSession(date, current[o].id) }
                    }
                    NavigationLink {
                        ExercisePicker { id in store.addExtra(date, id) }
                    } label: {
                        Label("Добавить упражнение", systemImage: "plus.circle.fill")
                    }
                }

                Section {
                    Button("Вернуть как по плану", role: .destructive) {
                        store.resetSession(date)
                    }
                }
            }
            .navigationTitle(date == Days.today ? "Сегодня" : Days.full[Days.dow(date)] + ", " + Days.dateShort(date))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") { dismiss() }.bold()
                }
            }
        }
    }
}
