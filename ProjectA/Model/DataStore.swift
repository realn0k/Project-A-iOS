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
// iPhone держит у себя копию всех файлов и меняет только то, что умеет.
@MainActor
final class DataStore: ObservableObject {
    static let dataFiles = ["visits.txt", "protein.txt", "strength.txt", "weight.txt", "settings.txt", "profile.txt",
                            "programs.txt", "food.txt", "supplements.txt", "supp_log.txt", "workouts.txt"]

    @Published private(set) var revision = 0
    @Published private(set) var programs: [TrainingProgram] = []
    @Published private(set) var activeProgramId = ""
    @Published private(set) var library: [String: LibraryExercise] = [:]
    @Published var visits: Set<String> = []
    @Published var strength: [StrengthRecord] = []
    @Published var logs: [String: WorkoutLog] = [:]
    @Published private(set) var profile: [String: String] = [:]
    @Published private(set) var changedFiles: Set<String> = []
    @Published private(set) var lastPull = ""

    private var files: [String: [String]] = [:]
    let dir: URL

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        dir = base.appendingPathComponent("ProjectA/Data", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        changedFiles = Set(UserDefaults.standard.stringArray(forKey: "sync.changed") ?? [])
        lastPull = UserDefaults.standard.string(forKey: "sync.lastPull") ?? ""
        load()
    }

    var hasData: Bool { !programs.isEmpty }

    // MARK: чтение

    func load() {
        files = [:]
        for name in DataStore.dataFiles + ["library.txt"] {
            let url = dir.appendingPathComponent(name)
            if let text = try? String(contentsOf: url, encoding: .utf8) {
                files[name] = DataStore.lines(text)
            }
        }
        parseAll()
    }

    nonisolated static func lines(_ text: String) -> [String] {
        var t = text
        if t.unicodeScalars.first == "\u{FEFF}" { t = String(t.unicodeScalars.dropFirst()) }
        var list = t.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        while let last = list.last, last.isEmpty { list.removeLast() }
        return list
    }

    private func parseAll() {
        // профиль (key=value)
        var prof: [String: String] = [:]
        for line in (files["settings.txt"] ?? []) + (files["profile.txt"] ?? []) {
            guard let eq = line.firstIndex(of: "=") else { continue }
            let k = line[..<eq].trimmingCharacters(in: .whitespaces)
            let v = line[line.index(after: eq)...].trimmingCharacters(in: .whitespaces)
            if !k.isEmpty { prof[k] = v }
        }
        profile = prof
        activeProgramId = prof["activeProgram"] ?? ""

        // библиотека упражнений (присылает компьютер)
        var lib: [String: LibraryExercise] = [:]
        for line in files["library.txt"] ?? [] {
            let f = line.components(separatedBy: "\t")
            if f.count < 6 { continue }
            lib[f[0]] = LibraryExercise(
                id: f[0], name: f[1], group: f[2],
                primary: f[3].isEmpty ? [] : f[3].components(separatedBy: "|"),
                secondary: f[4].isEmpty ? [] : f[4].components(separatedBy: "|"),
                bodyweight: f[5] == "1",
                kind: f.count > 6 ? f[6] : "",
                equip: f.count > 7 ? f[7] : "",
                pattern: f.count > 8 ? f[8] : "",
                level: f.count > 9 ? (Int(f[9]) ?? 1) : 1,
                purpose: f.count > 10 ? f[10] : "")
        }
        library = lib

        // программы
        var progs: [TrainingProgram] = []
        for line in files["programs.txt"] ?? [] {
            let f = line.components(separatedBy: "\t")
            guard let kind = f.first else { continue }
            if kind == "P" && f.count >= 7 {
                progs.append(TrainingProgram(id: f[1], name: f[2], description: f[3],
                                             days: (0..<7).map { PlanDay(index: $0) }))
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
        programs = progs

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
        revision += 1
    }

    // MARK: запись

    private func write(_ name: String, _ lines: [String], markChanged: Bool = true) {
        files[name] = lines
        let text = lines.isEmpty ? "" : lines.joined(separator: "\n") + "\n"
        try? text.write(to: dir.appendingPathComponent(name), atomically: true, encoding: .utf8)
        if markChanged {
            changedFiles.insert(name)
            UserDefaults.standard.set(Array(changedFiles), forKey: "sync.changed")
        }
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

    // MARK: пакет для синхронизации (формат резервной копии компьютера)

    func makeBundle(device: String) -> String {
        var out: [String] = ["PROJECTA-BACKUP 1",
                             "@@META source=iphone",
                             "@@META app=\(AppInfo.version)",
                             "@@META device=\(Fmt.clean(device))",
                             "@@META created=\(DataStore.stamp(Date()))",
                             "@@META changed=\(changedFiles.sorted().joined(separator: ","))"]
        for name in DataStore.dataFiles {
            out.append("@@FILE \(name)")
            out.append(contentsOf: files[name] ?? [])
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
    func applyBundle(_ text: String) throws -> String {
        guard let parsed = DataStore.parseBundle(text) else { throw SyncError.message("Это не данные Project A") }
        for name in DataStore.dataFiles {
            if let lines = parsed.files[name] {
                write(name, lines, markChanged: false)
            } else {
                files[name] = nil
                try? FileManager.default.removeItem(at: dir.appendingPathComponent(name))
            }
        }
        if let lib = parsed.files["library.txt"], !lib.isEmpty {
            write("library.txt", lib, markChanged: false)
        }
        changedFiles = []
        UserDefaults.standard.set([String](), forKey: "sync.changed")
        lastPull = DataStore.stamp(Date())
        UserDefaults.standard.set(lastPull, forKey: "sync.lastPull")
        load()
        return parsed.meta["device"] ?? ""
    }

    func markPushed() {
        changedFiles = []
        UserDefaults.standard.set([String](), forKey: "sync.changed")
    }

    // MARK: оформление

    var accent: Color {
        switch profile["themeAccent"] ?? "blue" {
        case "indigo": return Color(hex: 0x5E5CE6)
        case "purple": return Color(hex: 0xBF5AF2)
        case "pink": return Color(hex: 0xFF375F)
        case "red": return Color(hex: 0xFF453A)
        case "orange": return Color(hex: 0xFF9F0A)
        case "green": return Color(hex: 0x30D158)
        case "teal": return Color(hex: 0x40C8E0)
        default: return Color(hex: 0x0A84FF)
        }
    }

    var userName: String { profile["name"] ?? "" }
}
