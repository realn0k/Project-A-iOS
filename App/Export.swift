import Foundation

/// Tables for spreadsheets. Semicolons and a comma in numbers suit the Russian Excel.
enum ExportKind: String, CaseIterable, Identifiable {
    case tasks, journal, workouts, sets, food, body, supplements

    var id: String { rawValue }

    var title: String {
        switch self {
        case .tasks: return L("Задачи по дням", "Tasks by day")
        case .journal: return L("Дневник и настроение", "Journal and mood")
        case .workouts: return L("Тренировки", "Workouts")
        case .sets: return L("Подходы", "Sets")
        case .food: return L("Питание", "Food")
        case .body: return L("Вес и замеры", "Weight and measurements")
        case .supplements: return L("Добавки", "Supplements")
        }
    }

    var icon: String {
        switch self {
        case .tasks: return "checklist"
        case .journal: return "book.closed.fill"
        case .workouts: return "dumbbell.fill"
        case .sets: return "list.number"
        case .food: return "fork.knife"
        case .body: return "scalemass.fill"
        case .supplements: return "pills.fill"
        }
    }

    var color: String {
        switch self {
        case .tasks: return "#0A84FF"
        case .journal: return "#AC8E68"
        case .workouts: return "#FF453A"
        case .sets: return "#FF7A45"
        case .food: return "#FF9F0A"
        case .body: return "#66D4CF"
        case .supplements: return "#BF5AF2"
        }
    }
}

extension Store {
    /// Writes a table into a temporary file. nil when there is nothing to save.
    func exportFile(_ kind: ExportKind) -> URL? {
        let rows = exportRows(kind)
        guard rows.count > 1 else { return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ProjectA-\(kind.rawValue)-\(today.key).csv")
        do {
            try Data(Csv.file(rows).utf8).write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    private func exportRows(_ kind: ExportKind) -> [[String]] {
        switch kind {
        case .tasks: return taskRows()
        case .journal: return journalRows()
        case .workouts: return workoutRows()
        case .sets: return setRows()
        case .food: return foodRows()
        case .body: return bodyRows()
        case .supplements: return supplementRows()
        }
    }

    private func taskRows() -> [[String]] {
        var out = [[L("Дата", "Date"), L("Время", "Time"), L("Задача", "Task"), L("Список", "List"), L("Состояние", "State"), L("Сделано", "Count"), L("Цель", "Goal"),
                    L("Фокус, мин", "Focus, min"), L("Важность", "Priority"), L("Метки", "Tags"), L("Заметка", "Note")]]
        guard var day = book.series.values.compactMap(\.first?.from).min() else { return out }
        day = max(day, today - 1100)
        while day <= today {
            for t in sorted(book.tasks(on: day), day) {
                let s = book.state(t.id, day)
                let state = book.isDone(t, day) ? L("сделано", "done") : s.skip ? L("пропущено", "skipped") : L("не сделано", "not done")
                var row: [String] = [day.key, t.time.map(Clock.text) ?? "", t.title, list(t.list)?.name ?? "", state]
                row.append(t.counts ? String(s.count) : "")
                row.append(t.counts ? String(t.goal) : "")
                row.append(s.focus > 0 ? String(s.focus / 60) : "")
                row.append(t.priority == .none ? "" : t.priority.title)
                row.append(t.tags.joined(separator: ", "))
                row.append(t.note)
                out.append(row)
            }
            day = day + 1
        }
        return out
    }

    private func journalRows() -> [[String]] {
        var out = [[L("Дата", "Date"), L("Настроение", "Mood"), L("Энергия", "Energy"), L("Метки", "Tags"), L("Запись", "Entry"), L("Медитация, мин", "Meditation, min")]]
        for day in book.journalDays.union(book.moods.keys).union(book.sessions.keys).sorted() {
            let m = book.moods[day] ?? DayMood()
            let mind = (book.sessions[day] ?? []).reduce(0, +)
            let mood = m.mood > 0 ? String(m.mood) : "", energy = m.energy > 0 ? String(m.energy) : ""
            let minutes = mind > 0 ? String(max(1, mind / 60)) : ""
            out.append([day.key, mood, energy, m.tags.joined(separator: ", "), book.note(day), minutes])
        }
        return out
    }

    private func workoutRows() -> [[String]] {
        var out = [[L("Дата", "Date"), L("День недели", "Weekday"), L("Тренировка", "Workout"), L("Упражнений", "Exercises"), L("Подходов", "Sets"), L("Минут", "Minutes"),
                    L("Тоннаж, кг", "Volume, kg"), L("Ощущение", "Feeling"), L("Заметка", "Note")]]
        for day in visits.sorted() {
            let log = logs[day] ?? WorkoutLog(), info = sessions[day] ?? SessionInfo()
            let count = log.done.values.reduce(0, +)
            let kilos = volume(day)
            var row: [String] = [day.key, Names.weekdays[day.weekday], actual(day).focusTitle, String(log.done.count), String(count)]
            row.append(info.minutes.map { String($0) } ?? "")
            row.append(kilos > 0 ? Fmt.num(kilos) : "")
            row.append(info.feel > 0 ? String(info.feel) : "")
            row.append(info.note)
            out.append(row)
        }
        return out
    }

    private func setRows() -> [[String]] {
        var out = [[L("Дата", "Date"), L("Упражнение", "Exercise"), L("Подход", "Set"), L("Вид", "Kind"), L("Вес, кг", "Weight, kg"), L("Повторы", "Reps"), "RPE", L("Расчётный максимум", "Estimated max")]]
        for day in sets.keys.sorted() {
            for (id, list) in (sets[day] ?? [:]).sorted(by: { $0.key < $1.key }) {
                for (i, s) in list.enumerated() where s.done {
                    let best = Strength.oneRepMax(weight: s.weight, reps: s.reps)
                    var row: [String] = [day.key, library[id]?.title ?? id, String(i + 1), s.kind.title, Fmt.num(s.weight, 2), String(s.reps)]
                    row.append(s.rpe > 0 ? Fmt.num(s.rpe) : "")
                    row.append(s.kind == .warm || best <= 0 ? "" : Fmt.num(best))
                    out.append(row)
                }
            }
        }
        // Bests from before version 2, when separate sets were not kept.
        for r in strength.sorted(by: { $0.day < $1.day }) where sets[r.day]?[r.exId] == nil {
            let kind = r.isMax ? L("Максимум", "Max") : L("Лучший", "Best")
            out.append([r.day.key, library[r.exId]?.title ?? r.exId, "", kind, Fmt.num(r.weight, 2), String(r.reps), "", Fmt.num(r.oneRepMax)])
        }
        return out
    }

    private func foodRows() -> [[String]] {
        let units: [String] = Metric.allCases.map { "\($0.title), \($0.unit)" }
        var out: [[String]] = [[L("Дата", "Date"), L("Время", "Time"), L("Что", "Food")] + units]
        for day in food.keys.sorted() {
            for e in food[day] ?? [] {
                let values: [String] = Metric.allCases.map { m in Fmt.num(m == .kcal ? e.kcal : e.value(m)) }
                out.append([day.key, e.time, e.name] + values)
            }
        }
        return out
    }

    private func bodyRows() -> [[String]] {
        let parts: [String] = BodyPart.allCases.map { "\($0.title), \($0.unit)" }
        var out: [[String]] = [[L("Дата", "Date"), L("Вес, кг", "Weight, kg")] + parts]
        for day in Set(weights.keys).union(measures.keys).sorted() {
            var row: [String] = [day.key]
            if let w = weights[day] { row.append(Fmt.num(w, 2)) } else { row.append("") }
            for p in BodyPart.allCases {
                if let v = measures[day]?[p.rawValue] { row.append(Fmt.num(v)) } else { row.append("") }
            }
            out.append(row)
        }
        return out
    }

    private func supplementRows() -> [[String]] {
        var out = [[L("Дата", "Date"), L("Добавка", "Supplement"), L("Приёмов", "Taken"), L("Доза", "Dose"), L("Единица", "Unit")]]
        for day in suppTaken.keys.sorted() {
            for s in supplements {
                let n = taken(s, day).count
                if n > 0 { out.append([day.key, s.name, "\(n)", Fmt.num(plan(s, day).dose, 2), Supplement.unitTitle(s.unit)]) }
            }
        }
        return out
    }
}
