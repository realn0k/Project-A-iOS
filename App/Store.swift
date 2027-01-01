import SwiftUI

/// All user data in memory. Views read it directly; every change goes through a method here,
/// which saves the file, marks it for the computer and refreshes reminders and widgets.
@Observable
final class Store {
    static let shared = Store()

    @ObservationIgnored let disk = Disk()
    @ObservationIgnored private var dirty: Set<String> = []
    @ObservationIgnored private var flushTask: Task<Void, Never>?
    @ObservationIgnored private var outsideTask: Task<Void, Never>?
    /// Grows with every change, so sending can notice edits made meanwhile.
    @ObservationIgnored private(set) var revision = 0

    // Shared with the computer
    var programs: [TrainingProgram] = []
    var programsAreDefault = false
    var visits: Set<Day> = []
    var strength: [StrengthRecord] = []
    var weights: [Day: Double] = [:]
    var logs: [Day: WorkoutLog] = [:]
    var profile: [String: String] = [:]
    var food: [Day: [FoodEntry]] = [:]
    var supplements: [Supplement] = []
    var suppTaken: [Day: [String: Set<Int>]] = [:]
    var custom: [LibraryExercise] = []
    var book = TaskBook()
    @ObservationIgnored private var settingsLines: [String] = []
    @ObservationIgnored private var proteinLines: [String] = []

    // Only in this app
    var sets: [Day: [String: [SetEntry]]] = [:]
    var sessions: [Day: SessionInfo] = [:]
    var measures: [Day: [String: Double]] = [:]
    var foods: [FoodItem] = []
    /// Servings left, by supplement id.
    var stock: [String: Double] = [:]

    // Built in
    private(set) var library: [String: LibraryExercise] = [:]
    private(set) var libraryOrder: [String] = []
    private(set) var catalog: [TrainingProgram] = []
    private(set) var foodTable: [FoodItem] = []

    /// Changes at midnight, so every screen follows the new day.
    var today = Day.today
    /// Unsent changes for the computer.
    var changedFiles: Set<String> = []
    var changedKeys: Set<String> = []

    private init() {
        let d = UserDefaults.standard
        changedFiles = Set(d.stringArray(forKey: "sync.changed") ?? [])
        changedKeys = Set(d.stringArray(forKey: "sync.profileKeys") ?? [])
        load()
    }

    // MARK: Loading

    private static func bundled(_ name: String) -> [String] {
        guard let url = Bundle.main.url(forResource: name, withExtension: "txt"), let bytes = try? Data(contentsOf: url) else { return [] }
        return Lines.split(String(decoding: bytes, as: UTF8.self))
    }

    func load() {
        // The computer may send a newer exercise list.
        let own = disk.read("library.txt")
        let built = LibraryExercise.parse(own.isEmpty ? Store.bundled("library") : own)
        let base = built.isEmpty ? LibraryExercise.parse(Store.bundled("library")) : built
        custom = LibraryExercise.parse(disk.read("custom_exercises.txt"), custom: true)
        library = Dictionary(base.map { ($0.id, $0) }, uniquingKeysWith: { _, b in b })
        libraryOrder = base.map(\.id)
        for e in custom { library[e.id] = e }
        catalog = TrainingProgram.parse(Store.bundled("catalog"))
        foodTable = FoodItem.parse(Store.bundled("foods"))

        programs = TrainingProgram.parse(disk.read("programs.txt"))
        programsAreDefault = programs.isEmpty
        if programs.isEmpty { programs = TrainingProgram.parse(Store.bundled("default_program")) }
        visits = Set(disk.read("visits.txt").compactMap { Day(key: $0.trimmingCharacters(in: .whitespaces)) })
        strength = StrengthRecord.parse(disk.read("strength.txt"))
        weights = [:]
        for line in disk.read("weight.txt") {
            let p = line.components(separatedBy: "\t")
            if p.count > 1, let day = Day(key: p[0]), let v = Fmt.double(p[1]), v > 0 { weights[day] = v }
        }
        logs = WorkoutLog.parse(disk.read("workouts.txt"))
        profile = Profile.parse(disk.read("profile.txt"))
        settingsLines = disk.read("settings.txt")
        proteinLines = disk.read("protein.txt")
        food = FoodEntry.parse(disk.read("food.txt"))
        supplements = disk.read("supplements.txt").compactMap(Supplement.parse)
        suppTaken = [:]
        for line in disk.read("supp_log.txt") {
            let p = line.components(separatedBy: "\t")
            if p.count > 2, let day = Day(key: p[0]), let n = Int(p[2]), n >= 0 { suppTaken[day, default: [:]][p[1], default: []].insert(n) }
        }
        book = TaskBook(base: disk.read("daily.txt"), plus: disk.read("tasks_plus.txt"))

        sets = [:]
        for line in disk.read("sets.txt") {
            let p = line.components(separatedBy: "\t")
            if p.count == 3, let day = Day(key: p[0]), let list = Json.decode([SetEntry].self, p[2]) { sets[day, default: [:]][p[1]] = list }
        }
        sessions = [:]
        for line in disk.read("sessions.txt") {
            let p = line.components(separatedBy: "\t")
            if p.count == 2, let day = Day(key: p[0]), let s = Json.decode(SessionInfo.self, p[1]) { sessions[day] = s }
        }
        measures = [:]
        for line in disk.read("measures.txt") {
            let p = line.components(separatedBy: "\t")
            if p.count == 3, let day = Day(key: p[0]), let v = Fmt.double(p[2]) { measures[day, default: [:]][p[1]] = v }
        }
        foods = disk.read("foods.txt").compactMap { Json.decode(FoodItem.self, $0) }
        stock = [:]
        for line in disk.read("supp_stock.txt") {
            let p = line.components(separatedBy: "\t")
            if p.count == 2, let v = Fmt.double(p[1]) { stock[p[0]] = v }
        }
        Theme.shared.apply(profile: profile)
    }

    // MARK: Saving

    func lines(of name: String) -> [String] {
        switch name {
        case "visits.txt": return visits.sorted().map(\.key)
        case "protein.txt": return proteinLines
        case "strength.txt": return strength.map(\.line)
        case "weight.txt": return weights.keys.sorted().map { "\($0.key)\t\(Fmt.file(weights[$0]!))" }
        case "settings.txt": return settingsLines
        case "profile.txt": return Profile.lines(profile)
        case "programs.txt": return programsAreDefault ? [] : TrainingProgram.lines(programs)
        case "food.txt": return FoodEntry.lines(food)
        case "supplements.txt": return supplements.map(\.line)
        case "supp_log.txt":
            return suppTaken.keys.sorted().flatMap { day in
                suppTaken[day]!.keys.sorted().flatMap { id in suppTaken[day]![id]!.sorted().map { "\(day.key)\t\(id)\t\($0)" } }
            }
        case "workouts.txt": return WorkoutLog.lines(logs)
        case "custom_exercises.txt": return custom.map(\.customLine)
        case "daily.txt": return book.base.lines()
        case "tasks_plus.txt": return book.plus.lines()
        case "sets.txt":
            return sets.keys.sorted().flatMap { day in
                sets[day]!.keys.sorted().filter { !sets[day]![$0]!.isEmpty }.map { "\(day.key)\t\($0)\t\(Json.encode(sets[day]![$0]!))" }
            }
        case "sessions.txt": return sessions.keys.sorted().map { "\($0.key)\t\(Json.encode(sessions[$0]!))" }
        case "measures.txt":
            return measures.keys.sorted().flatMap { day in measures[day]!.keys.sorted().map { "\(day.key)\t\($0)\t\(Fmt.file(measures[day]![$0]!))" } }
        case "foods.txt": return foods.map { Json.encode($0) }
        case "supp_stock.txt": return stock.keys.sorted().map { "\($0)\t\(Fmt.file(stock[$0]!))" }
        default: return []
        }
    }

    /// Marks files as changed. They are written in a moment, so a burst of taps is one write.
    func touch(_ names: String..., quiet: Bool = false) {
        dirty.formUnion(names)
        revision += 1
        let shared = names.filter(Backup.shared.contains)
        if !shared.isEmpty {
            changedFiles.formUnion(shared)
            UserDefaults.standard.set(changedFiles.sorted(), forKey: "sync.changed")
        }
        flushTask?.cancel()
        flushTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(350))
            if !Task.isCancelled { self?.flush() }
        }
        if !quiet { outside() }
    }

    func flush() {
        flushTask?.cancel()
        for name in dirty { disk.write(name, lines(of: name)) }
        dirty = []
    }

    /// Before the app goes to sleep.
    func flushNow() {
        flush()
        disk.finish()
    }

    /// Reminders, badge and widgets follow the data with a short delay.
    func outside() {
        outsideTask?.cancel()
        outsideTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(700))
            if Task.isCancelled { return }
            Notifier.shared.replan()
            WidgetBridge.update()
        }
    }

    func markSent() {
        changedFiles = []
        changedKeys = []
        UserDefaults.standard.removeObject(forKey: "sync.changed")
        UserDefaults.standard.removeObject(forKey: "sync.profileKeys")
    }

    // MARK: Profile

    func setProfile(_ key: String, _ value: String?) {
        guard profile[key] != value else { return }
        if let value, !value.isEmpty { profile[key] = value } else { profile[key] = nil }
        changedKeys.insert(key)
        UserDefaults.standard.set(changedKeys.sorted(), forKey: "sync.profileKeys")
        touch("profile.txt")
        if key.hasPrefix("theme") { Theme.shared.apply(profile: profile) }
    }

    func profileBinding(_ key: String, _ fallback: String = "") -> Binding<String> {
        Binding(get: { self.profile[key] ?? fallback }, set: { self.setProfile(key, $0) })
    }

    func profileFlag(_ key: String) -> Binding<Bool> {
        Binding(get: { self.profile[key] == "1" }, set: { self.setProfile(key, $0 ? "1" : "0") })
    }

    /// Latest body weight: the log first, then the profile.
    var bodyWeight: Double? {
        if let day = weights.keys.max() { return weights[day] }
        return profile["weight"].flatMap(Fmt.double)
    }

    var norms: Norms {
        var p = profile
        if let w = bodyWeight { p["weight"] = Fmt.file(w) }
        return Norms(profile: p, trainingDays: active?.daysPerWeek)
    }

    func setWeight(_ value: Double?, on day: Day) {
        weights[day] = value
        if let value, day == weights.keys.max() { setProfile("weight", Fmt.file(value)) }
        touch("weight.txt")
    }

    // MARK: Day change

    /// Called when the app opens and at midnight.
    func newDay() {
        let now = Day.today
        if now != today { today = now }
        if !disk.broken.isEmpty { load() }
        if Prefs.shared.carryOver {
            var copy = book
            if copy.carryOver(today: now) > 0 {
                book = copy
                touch("daily.txt", "tasks_plus.txt")
            }
        }
        closeOldSessions()
    }

    // MARK: Backup files

    var allLines: [String: [String]] {
        var out: [String: [String]] = [:]
        for name in Backup.all { out[name] = lines(of: name) }
        return out
    }

    func backupText() -> String {
        Backup.full(files: allLines, app: AppInfo.version, device: AppInfo.device, created: Backup.stamp(Date()))
    }

    /// Text for the computer.
    func exchangeText(auto: Bool) -> String {
        Backup.forComputer(files: allLines, changed: changedFiles, profileKeys: changedKeys, auto: auto, app: AppInfo.version,
                           device: AppInfo.device, created: Backup.stamp(Date()), shareJournal: Prefs.shared.shareJournal)
    }

    /// Puts files from a backup or from the computer in place of the current ones.
    /// `daily.txt` is merged row by row, so tasks ticked here are never lost.
    func apply(_ content: Backup.Content, fromComputer: Bool) {
        flushNow()
        saveBackup(name: "before-load")
        for name in Backup.all {
            guard let lines = content.files[name] else { continue }
            switch name {
            case "daily.txt":
                if fromComputer {
                    var copy = book
                    copy.merge(base: lines)
                    disk.write(name, copy.base.lines())
                } else {
                    disk.write(name, lines)
                }
            default:
                if lines.isEmpty { disk.delete(name) } else { disk.write(name, lines) }
            }
        }
        if let lines = content.files["library.txt"], !lines.isEmpty { disk.write("library.txt", lines) }
        disk.finish()
        dirty = []
        load()
        if fromComputer {
            // Tasks were merged, so the unsent ones still have to reach the computer.
            let tasks = changedFiles.contains("daily.txt")
            markSent()
            if tasks { changedFiles = ["daily.txt"] }
        } else {
            changedFiles.formUnion(Backup.shared)
        }
        UserDefaults.standard.set(changedFiles.sorted(), forKey: "sync.changed")
        newDay()
        outside()
    }

    @discardableResult
    func saveBackup(name: String) -> URL? {
        let url = Disk.backups.appendingPathComponent("\(name)-\(Day.today.key).pab")
        do {
            try Data(backupText().utf8).write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    /// One automatic copy a day, the last ten are kept.
    func autoBackup() {
        guard Prefs.shared.autoBackup, disk.broken.isEmpty else { return }
        let url = Disk.backups.appendingPathComponent("auto-\(Day.today.key).pab")
        guard !FileManager.default.fileExists(atPath: url.path) else { return }
        guard !visits.isEmpty || !book.series.isEmpty || !food.isEmpty || !weights.isEmpty else { return }
        saveBackup(name: "auto")
        let files = (try? FileManager.default.contentsOfDirectory(at: Disk.backups, includingPropertiesForKeys: nil)) ?? []
        let old = files.filter { $0.lastPathComponent.hasPrefix("auto-") }.sorted { $0.lastPathComponent > $1.lastPathComponent }
        for file in old.dropFirst(10) { try? FileManager.default.removeItem(at: file) }
    }

    // MARK: Reset

    enum Part: String, CaseIterable, Identifiable {
        case tasks, workouts, programs, food, supplements, measures, profile
        var id: String { rawValue }

        var title: String {
            switch self {
            case .tasks: return L("Задачи, дневник и медитация", "Tasks, journal and meditation")
            case .workouts: return L("Тренировки, веса, вес тела", "Workouts, lifts and body weight")
            case .programs: return L("Программы и свои упражнения", "Programs and own exercises")
            case .food: return L("Записи еды", "Food log")
            case .supplements: return L("Добавки и отметки", "Supplements and intake")
            case .measures: return L("Замеры и фото", "Measurements and photos")
            case .profile: return L("Профиль и нормы", "Profile and goals")
            }
        }
    }

    func reset(_ parts: Set<Part>) {
        saveBackup(name: "before-reset")
        if parts.contains(.tasks) {
            // Rows are blanked, not removed, so the computer clears them too.
            var empty = book
            empty.revert(to: TaskBook())
            book = empty
            touch("daily.txt", "tasks_plus.txt")
        }
        if parts.contains(.workouts) {
            visits = []; strength = []; logs = [:]; weights = [:]; sets = [:]; sessions = [:]
            touch("visits.txt", "strength.txt", "workouts.txt", "weight.txt", "sets.txt", "sessions.txt")
        }
        if parts.contains(.programs) {
            custom = []
            programs = TrainingProgram.parse(Store.bundled("default_program"))
            programsAreDefault = true
            setProfile("activeProgram", nil)
            touch("programs.txt", "custom_exercises.txt")
        }
        if parts.contains(.food) { food = [:]; foods = []; touch("food.txt", "foods.txt") }
        if parts.contains(.supplements) { supplements = []; suppTaken = [:]; stock = [:]; touch("supplements.txt", "supp_log.txt", "supp_stock.txt") }
        if parts.contains(.measures) {
            measures = [:]
            try? FileManager.default.removeItem(at: disk.folder("Photos"))
            touch("measures.txt")
        }
        if parts.contains(.profile) {
            for key in profile.keys where key != "activeProgram" { setProfile(key, nil) }
        }
        flushNow()
        load()
        outside()
    }

    func setLibrary(_ exercise: LibraryExercise?, id: String) { library[id] = exercise }
}
