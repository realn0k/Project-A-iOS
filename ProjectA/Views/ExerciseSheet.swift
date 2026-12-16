import SwiftUI
import Charts

// Экран упражнения: цель, запись подхода, график и история
struct ExerciseSheet: View {
    @EnvironmentObject var store: DataStore
    @Environment(\.dismiss) private var dismiss
    let ex: PlanExercise
    let date: Date

    @State private var weight = ""
    @State private var reps = ""
    @State private var isMax = false

    private var info: LibraryExercise? { store.exInfo(ex.id) }
    @AppStorage(Pref.body3D) private var show3D = true
    private var bodyweight: Bool { info?.bodyweight ?? false }

    private struct Point: Identifiable {
        let id: Int
        let date: Date
        let value: Double
    }

    private var points: [Point] {
        let recs = store.records(ex.id).filter { !$0.isMax }
        var list: [Point] = []
        for (i, r) in recs.enumerated() {
            if let d = Days.date(r.date) { list.append(Point(id: i, date: d, value: DataStore.setScore(r))) }
        }
        return list
    }

    var body: some View {
        NavigationStack {
            List {
                if let info = info {
                    Section {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(info.group + (info.primary.isEmpty ? "" : " · " + info.primary.joined(separator: ", ")))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.accentColor)
                            if !info.purpose.isEmpty {
                                Text(info.purpose).font(.subheadline).foregroundStyle(.secondary)
                            }
                            if !ex.reps.isEmpty {
                                Text("По программе: \(ex.sets) × \(ex.reps)").font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    if show3D && !(info.primary.isEmpty && info.secondary.isEmpty) {
                        Section {
                            MuscleBodyCard(title: "Какие мышцы работают", exercises: [ex.id], height: 260)
                                .listRowBackground(Color.clear)
                                .listRowInsets(EdgeInsets())
                        }
                    }
                }

                let t = store.target(ex)
                if t.has {
                    Section("Цель на следующий раз") {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(t.text)
                                .font(.system(size: 26, weight: .bold, design: .rounded))
                                .foregroundStyle(t.weightUp ? Color.warnOrange : Color.accentColor)
                            Text(t.weightUp ? "Верх диапазона взят — \(t.hint) и снова с \(t.reps) повторений."
                                            : "Тот же вес: \(t.hint). Дойдёшь до верха диапазона — добавим вес.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 2)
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
                    }
                    Toggle("Максимум на 1 раз", isOn: $isMax)
                    Button {
                        save()
                    } label: {
                        Label("Записать", systemImage: "plus.circle.fill").font(.headline)
                    }
                } header: {
                    Text("Записать подход · " + (date == Days.today ? "сегодня" : Days.dateShort(date)))
                }

                if points.count >= 2 {
                    Section("Рост силы (примерный максимум на 1 раз)") {
                        Chart(points) { p in
                            LineMark(x: .value("Дата", p.date), y: .value("Сила", p.value))
                                .interpolationMethod(.catmullRom)
                                .foregroundStyle(Color.accentColor)
                            PointMark(x: .value("Дата", p.date), y: .value("Сила", p.value))
                                .foregroundStyle(Color.accentColor)
                        }
                        .frame(height: 170)
                        .padding(.vertical, 6)
                    }
                }

                let history = store.records(ex.id).reversed().map { $0 }
                Section("История") {
                    if history.isEmpty {
                        Text("Пока нет записей").foregroundStyle(.secondary)
                    }
                    ForEach(history) { r in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(r.isMax ? "Максимум: " + store.formatWeight(r.weight, bodyweight: bodyweight)
                                             : store.formatSet(r, bodyweight: bodyweight))
                                    .font(.body.weight(.semibold))
                                if let d = Days.date(r.date) {
                                    Text(Days.dateShort(d)).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            if r.isMax {
                                Image(systemName: "trophy.fill").foregroundStyle(Color(hex: 0xFFD60A))
                            }
                        }
                    }
                    .onDelete { offsets in
                        for o in offsets where o < history.count { store.deleteRecord(history[o].id) }
                    }
                }
            }
            .navigationTitle(store.exName(ex.id))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") { dismiss() }.bold()
                }
            }
            .onAppear {
                let t = store.target(ex)
                if t.has {
                    weight = t.weight > 0 ? Fmt.show(t.weight) : ""
                    reps = t.reps > 0 ? "\(t.reps)" : ""
                } else if let last = store.lastWorking(ex.id) {
                    weight = last.weight > 0 ? Fmt.show(last.weight) : ""
                }
            }
        }
    }

    private func save() {
        let w = weight.trimmingCharacters(in: .whitespaces).isEmpty ? 0 : (Fmt.parse(weight) ?? -1)
        let r = isMax ? (Int(reps) ?? 1) : (Int(reps.trimmingCharacters(in: .whitespaces)) ?? 0)
        guard r >= 1, r <= 100, w >= 0, w <= 1000, (w > 0 || bodyweight) else {
            Haptic.error()
            return
        }
        store.addRecord(ex.id, isMax: isMax, weight: w, reps: isMax ? 1 : r, date: date)
        // упражнение есть в тренировке этого дня — сразу ставим галочку
        if !isMax, let planned = store.sessionExercises(date).first(where: { $0.id == ex.id }), !store.isDone(date, ex.id), date <= Days.today {
            store.setDone(date, planned, true)
        }
        Haptic.done()
        reps = ""
        isMax = false
    }
}
