import Foundation
import SwiftUI

enum SyncError: LocalizedError {
    case message(String)

    var errorDescription: String? {
        switch self {
        case .message(let m): return m
        }
    }
}

// Все данные приложения. Хранятся теми же текстовыми файлами, что и на компьютере:
// iPhone держит у себя копию всех файлов, меняет их и отправляет компьютеру изменённые.
@MainActor
final class DataStore: ObservableObject {
    static let dataFiles = ["visits.txt", "protein.txt", "strength.txt", "weight.txt", "settings.txt", "profile.txt",
                            "programs.txt", "food.txt", "supplements.txt", "supp_log.txt", "workouts.txt", "custom_exercises.txt", DayBook.file]

    var book = DayBook()
    @Published var writeFailure: String?
    @Published var revision = 0
    @Published var programs: [TrainingProgram] = []
    @Published var activeProgramId = ""
    @Published var library: [String: LibraryExercise] = [:]
    @Published var libraryOrder: [String] = []
    @Published var catalog: [TrainingProgram] = []
    @Published var visits: Set<String> = []
    @Published var strength: [StrengthRecord] = []
    @Published var logs: [String: WorkoutLog] = [:]
    @Published var profile: [String: String] = [:]
    @Published var weightLog: [WeightPoint] = []
    @Published var food: [String: [FoodEntry]] = [:]
    @Published var supplements: [Supplement] = []
    @Published var suppTaken: [String: Set<String>] = [:]
    @Published private(set) var changedFiles: Set<String> = []
    @Published private(set) var changedProfileKeys: Set<String> = []
    @Published private(set) var lastPull = ""
    @Published var programsAreDefault = false

    var files: [String: [String]] = [:]
    let dir: URL

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        dir = base.appendingPathComponent("ProjectA/Data", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        changedFiles = Set(UserDefaults.standard.stringArray(forKey: "sync.changed") ?? [])
        changedProfileKeys = Set(UserDefaults.standard.stringArray(forKey: "sync.profileKeys") ?? [])
        lastPull = UserDefaults.standard.string(forKey: "sync.lastPull") ?? ""
        load()
    }

    var hasData: Bool { !programs.isEmpty }
    var everSynced: Bool { !lastPull.isEmpty }

    // MARK: чтение

    func load() {
        files = [:]
        for name in DataStore.dataFiles + ["library.txt"] {
            let url = dir.appendingPathComponent(name)
            if let text = try? String(contentsOf: url, encoding: .utf8) {
                files[name] = DataStore.lines(text)
            }
        }
        book = DayBook(files[DayBook.file] ?? [])
        parseAll()
    }

    nonisolated static func lines(_ text: String) -> [String] {
        var t = text
        if t.unicodeScalars.first == "\u{FEFF}" { t = String(t.unicodeScalars.dropFirst()) }
        var list = t.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        while let last = list.last, last.isEmpty { list.removeLast() }
        return list
    }

    nonisolated static func resource(_ name: String) -> [String] {
        guard let url = Bundle.main.url(forResource: name, withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return lines(text)
    }

    nonisolated static func lineKey(_ line: String) -> String {
        guard let eq = line.firstIndex(of: "=") else { return "" }
        return line[..<eq].trimmingCharacters(in: .whitespaces)
    }

    private func parseAll() {
        // профиль (key=value); settings.txt — от старых версий компьютера
        var prof: [String: String] = [:]
        for line in (files["settings.txt"] ?? []) + (files["profile.txt"] ?? []) {
            guard let eq = line.firstIndex(of: "=") else { continue }
            let k = line[..<eq].trimmingCharacters(in: .whitespaces)
            let v = line[line.index(after: eq)...].trimmingCharacters(in: .whitespaces)
            if !k.isEmpty { prof[k] = v }
        }
        profile = prof
        activeProgramId = prof["activeProgram"] ?? ""

        // справочник: встроенный (с техникой) + то, что прислал компьютер
        var lib: [String: LibraryExercise] = [:]
        var order: [String] = []
        for source in [DataStore.resource("library"), files["library.txt"] ?? []] {
            for line in source {
                let f = line.components(separatedBy: "\t")
                if f.count < 6 || f[0].isEmpty || f[0].hasPrefix("my_") { continue }
                let old = lib[f[0]]
                var e = LibraryExercise(
                    id: f[0], name: f[1], group: f[2],
                    primary: f[3].isEmpty ? [] : f[3].components(separatedBy: "|"),
                    secondary: f[4].isEmpty ? [] : f[4].components(separatedBy: "|"),
                    bodyweight: f[5] == "1",
                    kind: f.count > 6 ? f[6] : "",
                    equip: f.count > 7 ? f[7] : "",
                    pattern: f.count > 8 ? f[8] : "",
                    level: f.count > 9 ? (Int(f[9]) ?? 1) : 1,
                    purpose: f.count > 10 ? f[10] : "",
                    tips: f.count > 11 && !f[11].isEmpty ? f[11].components(separatedBy: "|") : [])
                if e.tips.isEmpty, let o = old { e.tips = o.tips }
                if old == nil { order.append(e.id) }
                lib[e.id] = e
            }
        }
        // свои упражнения (с компьютера и с iPhone) — из custom_exercises.txt
        for e in DataStore.parseCustom(files["custom_exercises.txt"] ?? []) {
            if lib[e.id] == nil { order.append(e.id) }
            lib[e.id] = e
        }
        library = lib
        libraryOrder = order

        // каталог готовых программ (встроен)
        catalog = DataStore.parsePrograms(DataStore.resource("catalog"))

        // мои программы; если пусто — программа по умолчанию, как на компьютере
        var progs = DataStore.parsePrograms(files["programs.txt"] ?? [])
        programsAreDefault = false
        if progs.isEmpty {
            progs = DataStore.parsePrograms(DataStore.resource("default_program"))
            programsAreDefault = !progs.isEmpty
        }
        programs = progs
        if !programs.contains(where: { $0.id == activeProgramId }) {
            activeProgramId = programs.first?.id ?? ""
        }

        // посещения
        var vis: Set<String> = []
        for line in files["visits.txt"] ?? [] {
            let k = line.trimmingCharacters(in: .whitespaces)
            if Days.date(k) != nil { vis.insert(k) }
        }
        visits = vis

        // силовые записи
        var recs: [StrengthRecord] = []
        for (i, line) in (files["strength.txt"] ?? []).enumerated() {
            let p = line.components(separatedBy: "\t")
            if p.count < 6 { continue }
            guard Days.date(p[2]) != nil, let w = Double(p[4]), let r = Int(p[5]) else { continue }
            recs.append(StrengthRecord(id: p[0], exId: p[1], date: p[2], isMax: p[3] == "M", weight: w, reps: r, seq: i))
        }
        strength = recs

        // вес тела
        var wl: [WeightPoint] = []
        for line in files["weight.txt"] ?? [] {
            let p = line.components(separatedBy: "\t")
            if p.count < 2 || Days.date(p[0]) == nil { continue }
            if let w = Double(p[1]), w > 0 { wl.append(WeightPoint(date: p[0], value: w)) }
        }
        weightLog = wl.sorted { $0.date < $1.date }

        // журнал тренировок
        var lg: [String: WorkoutLog] = [:]
        for line in files["workouts.txt"] ?? [] {
            let p = line.components(separatedBy: "\t")
            if p.count < 5 || Days.date(p[0]) == nil { continue }
            var log = WorkoutLog()
            if let d = Int(p[1]), d >= -2, d <= 6 { log.day = d }
            for item in p[2].components(separatedBy: ",") {
                guard let colon = item.lastIndex(of: ":"), colon != item.startIndex else { continue }
                let id = String(item[..<colon])
                let sets = Int(item[item.index(after: colon)...]) ?? 3
                log.done[id] = max(1, sets)
            }
            for id in p[3].components(separatedBy: ",") where !id.isEmpty && !log.extra.contains(id) { log.extra.append(id) }
            for id in p[4].components(separatedBy: ",") where !id.isEmpty && !log.removed.contains(id) { log.removed.append(id) }
            if !log.isEmpty { lg[p[0]] = log }
        }
        logs = lg

        parseNutrition()
        Palette.apply(accent: prof["themeAccent"] ?? "blue", background: prof["themeBg"] ?? "dark")
        revision += 1
    }

    nonisolated static func parsePrograms(_ lines: [String]) -> [TrainingProgram] {
        var progs: [TrainingProgram] = []
        for line in lines {
            let f = line.components(separatedBy: "\t")
            guard let kind = f.first else { continue }
            if kind == "P" && f.count >= 7 {
                var p = TrainingProgram.empty(id: f[1], name: f[2])
                p.description = f[3]
                p.goal = f[4]
                p.level = f[5]
                p.place = f[6].isEmpty ? "gym" : f[6]
                progs.append(p)
            } else if kind == "D" && f.count >= 6, !progs.isEmpty, let di = Int(f[1]), di >= 0, di <= 6 {
                let last = progs.count - 1
                progs[last].days[di].short = f[2]
                progs[last].days[di].focus = f[3]
                progs[last].days[di].muscles = f[4].isEmpty ? [] : f[4].components(separatedBy: "|")
                progs[last].days[di].notes = f[5].isEmpty ? [] : f[5].components(separatedBy: "|")
            } else if kind == "E" && f.count >= 6, !progs.isEmpty, let di = Int(f[1]), di >= 0, di <= 6 {
                let last = progs.count - 1
                progs[last].days[di].exercises.append(PlanExercise(id: f[2], sets: Int(f[3]) ?? 3, reps: f[4], note: f[5]))
            }
        }
        return progs
    }

    nonisolated static func programLines(_ programs: [TrainingProgram]) -> [String] {
        var lines: [String] = []
        for p in programs {
            lines.append("P\t\(Fmt.clean(p.id))\t\(Fmt.clean(p.name))\t\(Fmt.clean(p.description))\t\(Fmt.clean(p.goal))\t\(Fmt.clean(p.level))\t\(Fmt.clean(p.place))")
            for d in p.days {
                let muscles = d.muscles.map { Fmt.part($0) }.joined(separator: "|")
                let notes = d.notes.map { Fmt.part($0) }.joined(separator: "|")
                lines.append("D\t\(d.index)\t\(Fmt.clean(d.short))\t\(Fmt.clean(d.focus))\t\(muscles)\t\(notes)")
                for e in d.exercises {
                    lines.append("E\t\(d.index)\t\(Fmt.clean(e.id))\t\(e.sets)\t\(Fmt.clean(e.reps))\t\(Fmt.clean(e.note))")
                }
            }
        }
        return lines
    }

    // MARK: запись

    func write(_ name: String, _ lines: [String], markChanged: Bool = true) {
        let text = lines.isEmpty ? "" : lines.joined(separator: "\n") + "\n"
        do {
            try text.write(to: dir.appendingPathComponent(name), atomically: true, encoding: .utf8)
        } catch {
            writeFailure = error.localizedDescription
            return
        }
        files[name] = lines
        if name == DayBook.file { book = DayBook(lines) }
        if markChanged {
            changedFiles.insert(name)
            UserDefaults.standard.set(Array(changedFiles), forKey: "sync.changed")
        }
        revision += 1
    }

    func saveVisits() {
        write("visits.txt", visits.sorted())
    }

    func saveStrength() {
        write("strength.txt", strength.map {
            "\($0.id)\t\($0.exId)\t\($0.date)\t\($0.isMax ? "M" : "W")\t\(Fmt.file($0.weight))\t\($0.reps)"
        })
    }

    func saveWorkouts() {
        var lines: [String] = []
        for key in logs.keys.sorted() {
            guard let log = logs[key], !log.isEmpty else { continue }
            let done = log.done.keys.sorted().map { "\($0):\(log.done[$0] ?? 1)" }.joined(separator: ",")
            lines.append("\(key)\t\(log.day)\t\(done)\t\(log.extra.joined(separator: ","))\t\(log.removed.joined(separator: ","))")
        }
        write("workouts.txt", lines)
    }

    func savePrograms() {
        programsAreDefault = false
        write("programs.txt", DataStore.programLines(programs))
    }

    func saveWeightLog() {
        write("weight.txt", weightLog.sorted { $0.date < $1.date }.map { "\($0.date)\t\(Fmt.file($0.value))" })
    }

    // Профиль: меняются только переданные ключи, остальные строки (в том числе ключи компьютера) не трогаем
    func setProfile(_ pairs: [(String, String)]) {
        var lines = files["profile.txt"] ?? []
        if lines.isEmpty, let old = files["settings.txt"] { lines = old.filter { !DataStore.lineKey($0).isEmpty } }
        for (k, v) in pairs {
            let value = Fmt.clean(v).trimmingCharacters(in: .whitespaces)
            if let i = lines.firstIndex(where: { DataStore.lineKey($0) == k }) {
                lines[i] = k + "=" + value
            } else {
                lines.append(k + "=" + value)
            }
            profile[k] = value
            changedProfileKeys.insert(k)
        }
        UserDefaults.standard.set(Array(changedProfileKeys), forKey: "sync.profileKeys")
        write("profile.txt", lines)
        if pairs.contains(where: { $0.0 == "themeAccent" || $0.0 == "themeBg" }) {
            Palette.apply(accent: profile["themeAccent"] ?? "blue", background: profile["themeBg"] ?? "dark")
        }
    }

    // MARK: пакет для синхронизации (формат резервной копии компьютера)

    func makeBundle(device: String, auto: Bool = false) -> String {
        var out: [String] = ["PROJECTA-BACKUP 1",
                             "@@META source=iphone",
                             "@@META auto=\(auto ? "1" : "0")",
                             "@@META app=\(AppInfo.version)",
                             "@@META device=\(Fmt.clean(device))",
                             "@@META created=\(DataStore.stamp(Date()))",
                             "@@META changed=\(changedFiles.sorted().joined(separator: ","))",
                             "@@META profileKeys=\(changedProfileKeys.sorted().joined(separator: ","))"]
        for name in DataStore.dataFiles {
            out.append("@@FILE \(name)")
            let lines = files[name] ?? []
            if name == DayBook.file && !UserDefaults.standard.bool(forKey:"shareJournal") {
                out.append(contentsOf: lines.filter { !$0.hasPrefix("J.") })
            } else { out.append(contentsOf:lines) }
        }
        return out.joined(separator: "\n") + "\n"
    }

    // полный пакет — для резервной копии (всё, что есть на iPhone)
    func makeFullBundle(device: String) -> String {
        var out: [String] = ["PROJECTA-BACKUP 1",
                             "@@META source=backup",
                             "@@META app=\(AppInfo.version)",
                             "@@META device=\(Fmt.clean(device))",
                             "@@META created=\(DataStore.stamp(Date()))"]
        for name in DataStore.dataFiles {
            out.append("@@FILE \(name)")
            if name == "programs.txt" && (files[name] ?? []).isEmpty {
                out.append(contentsOf: DataStore.programLines(programs))
            } else {
                out.append(contentsOf: files[name] ?? [])
            }
        }
        return out.joined(separator: "\n") + "\n"
    }

    nonisolated static func stamp(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.string(from: d)
    }

    nonisolated static func parseBundle(_ text: String) -> (meta: [String: String], files: [String: [String]])? {
        let all = lines(text)
        guard let first = all.first, first.hasPrefix("PROJECTA-BACKUP") else { return nil }
        var meta: [String: String] = [:]
        var result: [String: [String]] = [:]
        var current: String? = nil
        for line in all.dropFirst() {
            if line.hasPrefix("@@META ") {
                if current == nil, let eq = line.firstIndex(of: "=") {
                    let k = line[line.index(line.startIndex, offsetBy: 7)..<eq].trimmingCharacters(in: .whitespaces)
                    meta[k] = String(line[line.index(after: eq)...])
                }
                continue
            }
            if line.hasPrefix("@@FILE ") {
                let name = String(line.dropFirst(7)).trimmingCharacters(in: .whitespaces)
                current = name
                result[name] = []
                continue
            }
            if let c = current { result[c, default: []].append(line) }
        }
        for (k, v) in result {
            var list = v
            while let last = list.last, last.isEmpty { list.removeLast() }
            result[k] = list
        }
        return (meta, result)
    }

    // Заменить все данные iPhone данными из пакета (с компьютера или из файла)
    @discardableResult
    func applyBundle(_ text: String, mergeDay: Bool = false) throws -> String {
        guard let parsed = DataStore.parseBundle(text) else { throw SyncError.message(tr("Это не данные Project A", "Invalid Project A backup")) }
        for name in DataStore.dataFiles {
            if let lines = parsed.files[name] {
                let next = name == DayBook.file && mergeDay ? DayBook(book.lines + lines).lines : lines
                write(name, next, markChanged: false)
                if let failure = writeFailure { throw SyncError.message(failure) }
            } else if name != DayBook.file {
                files[name] = nil
                try? FileManager.default.removeItem(at: dir.appendingPathComponent(name))
            }
        }
        if let lib = parsed.files["library.txt"], !lib.isEmpty {
            write("library.txt", lib, markChanged: false)
        }
        markPushed()
        lastPull = DataStore.stamp(Date())
        UserDefaults.standard.set(lastPull, forKey: "sync.lastPull")
        load()
        return parsed.meta["device"] ?? ""
    }

    func markPushed() {
        changedFiles = []
        changedProfileKeys = []
        UserDefaults.standard.set([String](), forKey: "sync.changed")
        UserDefaults.standard.set([String](), forKey: "sync.profileKeys")
    }

    // MARK: сброс выбранных данных (как «Сброс…» на компьютере)

    func resetParts(food: Bool, supps: Bool, training: Bool, programs resetPrograms: Bool, profile resetProfile: Bool) {
        var names: [String] = []
        if food { names += ["food.txt", "protein.txt"] }
        if supps { names += ["supplements.txt", "supp_log.txt"] }
        if training { names += ["visits.txt", "strength.txt", "workouts.txt", "weight.txt"] }
        if resetPrograms { names += ["programs.txt"] }
        if resetProfile { names += ["profile.txt", "settings.txt"] }
        for n in names {
            write(n, [], markChanged: true)
            try? FileManager.default.removeItem(at: dir.appendingPathComponent(n))
        }
        if resetProfile {
            changedProfileKeys = []
            UserDefaults.standard.set([String](), forKey: "sync.profileKeys")
        }
        load()
    }

    // MARK: полный сброс приложения — как будто его только что установили

    func wipeAll() {
        let fm = FileManager.default
        if let items = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
            for u in items { try? fm.removeItem(at: u) }
        }
        // Only the Project A data folder belongs to us in shared hosts.
        files = [:]
        changedFiles = []
        changedProfileKeys = []
        lastPull = ""
        load()
    }

    // MARK: оформление

    var accent: Color { Palette.accent }

    var userName: String { profile["name"] ?? "" }
}
