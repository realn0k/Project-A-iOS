import SwiftUI

/// Settings that belong to this phone only. Keys starting with `ui.`, `rest.` and a few others
/// are the ones version 1 used, so its choices survive the update.
@Observable
final class Prefs {
    static let shared = Prefs()

    private static let d = UserDefaults.standard
    private static func bool(_ key: String, _ fallback: Bool) -> Bool { d.object(forKey: key) as? Bool ?? fallback }
    private static func int(_ key: String, _ fallback: Int) -> Int { d.object(forKey: key) as? Int ?? fallback }
    private static func text(_ key: String, _ fallback: String) -> String { d.string(forKey: key) ?? fallback }
    private func set(_ value: Any?, _ key: String) { Prefs.d.set(value, forKey: key) }

    var english = Prefs.bool("english", false) { didSet { set(english, "english"); Lang.english = english } }

    // Tabs
    var tabs: [String] = Prefs.d.stringArray(forKey: "tabs.v2") ?? Prefs.firstTabs { didSet { set(tabs, "tabs.v2") } }
    var startTab = Prefs.text("startTab.v2", Prefs.oldStart) { didSet { set(startTab, "startTab.v2") } }
    var lastTab = Prefs.text("lastTab.v2", "today") { didSet { set(lastTab, "lastTab.v2") } }
    var tabLabels = Prefs.bool("ui.tabLabels", true) { didSet { set(tabLabels, "ui.tabLabels") } }

    /// Version 1 kept a number.
    private static var oldStart: String {
        guard let n = d.object(forKey: "startTab") as? Int else { return "today" }
        return [0: "training", 1: "food", 2: "supps", 5: "tasks"][n] ?? "today"
    }

    /// Tabs hidden in version 1 stay hidden.
    private static var firstTabs: [String] {
        var out = ["today", "tasks", "training"]
        if bool("ui.tab.nutrition", true) { out.append("food") }
        if bool("ui.tab.supps", true) { out.append("supps") }
        return out + ["progress"]
    }

    // Look and motion. 0 is off, 1 is calm, 2 is full.
    var motion = Prefs.int("ui.motion", Prefs.bool("ui.anim", true) ? 2 : 0) { didSet { set(motion, "ui.motion") } }
    var haptics = Prefs.bool("ui.haptics", true) { didSet { set(haptics, "ui.haptics") } }
    var sounds = Prefs.bool("ui.sounds", false) { didSet { set(sounds, "ui.sounds") } }
    var glow = Prefs.bool("ui.glow", true) { didSet { set(glow, "ui.glow") } }
    var blur = Prefs.bool("ui.blur", false) { didSet { set(blur, "ui.blur") } }
    var celebrate = Prefs.bool("ui.celebrate", true) { didSet { set(celebrate, "ui.celebrate") } }
    var font = Prefs.text("ui.font", "default") { didSet { set(font, "ui.font") } }
    var corners = Prefs.int("ui.corners", 20) { didSet { set(corners, "ui.corners") } }
    /// Themes the computer does not know; empty means the shared one is used.
    var ownAccent = Prefs.text("theme.accent", "") { didSet { set(ownAccent, "theme.accent") } }
    var ownBackground = Prefs.text("theme.bg", "") { didSet { set(ownBackground, "theme.bg") } }

    // Workout screen
    var weekStrip = Prefs.bool("ui.week", true) { didSet { set(weekStrip, "ui.week") } }
    var muscleSummary = Prefs.bool("ui.muscleSummary", true) { didSet { set(muscleSummary, "ui.muscleSummary") } }
    var targets = Prefs.bool("ui.targets", true) { didSet { set(targets, "ui.targets") } }
    var lastResult = Prefs.bool("ui.last", true) { didSet { set(lastResult, "ui.last") } }
    var dayNotes = Prefs.bool("ui.notes", true) { didSet { set(dayNotes, "ui.notes") } }
    var restAuto = Prefs.bool("rest.auto", true) { didSet { set(restAuto, "rest.auto") } }
    var restSeconds = Prefs.int("rest.seconds", 90) { didSet { set(restSeconds, "rest.seconds") } }
    var restIso = Prefs.int("rest.iso", 0) { didSet { set(restIso, "rest.iso") } }
    var askLog = Prefs.bool("askLog", true) { didSet { set(askLog, "askLog") } }
    var askEffort = Prefs.bool("ui.effort", false) { didSet { set(askEffort, "ui.effort") } }
    var keepAwake = Prefs.bool("ui.awake", true) { didSet { set(keepAwake, "ui.awake") } }
    var barWeight = Prefs.d.object(forKey: "bar.weight") as? Double ?? 20 { didSet { set(barWeight, "bar.weight") } }

    /// Target body weight in kilograms, 0 is not set.
    var goalWeight = Prefs.d.object(forKey: "body.goal") as? Double ?? 0 { didSet { set(goalWeight, "body.goal") } }

    // Tasks
    var taskGroup = Prefs.text("tasks.group", "time") { didSet { set(taskGroup, "tasks.group") } }
    var taskSort = Prefs.text("tasks.sort", "auto") { didSet { set(taskSort, "tasks.sort") } }
    var showDone = Prefs.bool("tasks.showDone", true) { didSet { set(showDone, "tasks.showDone") } }
    var compactTasks = Prefs.bool("tasks.compact", false) { didSet { set(compactTasks, "tasks.compact") } }
    var carryOver = Prefs.bool("tasks.carry", true) { didSet { set(carryOver, "tasks.carry") } }
    var subtasksFinish = Prefs.bool("tasks.subs", true) { didSet { set(subtasksFinish, "tasks.subs") } }
    var swipeRight = Prefs.text("tasks.swipeR", "done") { didSet { set(swipeRight, "tasks.swipeR") } }
    var swipeLeft = Prefs.text("tasks.swipeL", "tomorrow") { didSet { set(swipeLeft, "tasks.swipeL") } }
    var defaultAlert = Prefs.int("tasks.alert", 0) { didSet { set(defaultAlert, "tasks.alert") } }
    var focusMinutes = Prefs.int("focus.minutes", 25) { didSet { set(focusMinutes, "focus.minutes") } }
    var breakMinutes = Prefs.int("focus.break", 5) { didSet { set(breakMinutes, "focus.break") } }

    // Today screen blocks
    var todayBlocks: [String] = Prefs.d.stringArray(forKey: "today.blocks") ?? ["tasks", "training", "food", "water", "supps", "weight", "mood", "awards"] {
        didSet { set(todayBlocks, "today.blocks") }
    }

    // Meditation keeps its version 1 key.
    var meditationSeconds = Prefs.int("mind.duration", 300) { didSet { set(meditationSeconds, "mind.duration") } }
    var meditationBell = Prefs.bool("mind.bell", true) { didSet { set(meditationBell, "mind.bell") } }

    // Notifications
    var reminders: ReminderSettings = Prefs.loadReminders() { didSet { set(Json.encode(reminders), "reminders.v2") } }
    var snoozed: [Snooze] = Json.decode([Snooze].self, Prefs.text("snoozed.v2", "[]")) ?? [] { didSet { set(Json.encode(snoozed), "snoozed.v2") } }

    private static func loadReminders() -> ReminderSettings {
        if let saved = Json.decode(ReminderSettings.self, text("reminders.v2", "")) { return saved }
        var s = ReminderSettings()
        s.hideTitles = bool("privateTasks", false)
        // Version 1 had three ready periods, and dropped what fell into them.
        if let hours = [1: (22, 8), 2: (23, 7), 3: (21, 9)][int("quietHours", 0)] {
            s.quiet = true
            s.quietFrom = hours.0 * 60
            s.quietTo = hours.1 * 60
            s.quietMode = .skip
        }
        return s
    }

    // Exchange with the computer, same keys as before
    var pcHost = Prefs.text("pc.host", "") { didSet { set(pcHost, "pc.host") } }
    var pcCode = Prefs.text("pc.code", "") { didSet { set(pcCode, "pc.code") } }
    var syncMode = Prefs.text("sync.mode", "live") { didSet { set(syncMode, "sync.mode") } }
    var syncOnce = Prefs.bool("sync.once", false) { didSet { set(syncOnce, "sync.once") } }
    var pcStamp = Prefs.text("sync.pcStamp", "") { didSet { set(pcStamp, "sync.pcStamp") } }
    var handledPush = Prefs.text("pc.handledPush", "0") { didSet { set(handledPush, "pc.handledPush") } }
    var lastPull = Prefs.text("sync.lastPull", "") { didSet { set(lastPull, "sync.lastPull") } }
    var shareJournal = Prefs.bool("shareJournal", false) { didSet { set(shareJournal, "shareJournal") } }
    var githubRepo = Prefs.text("gh.repo", "realn0k/Project-A-iOS") { didSet { set(githubRepo, "gh.repo") } }
    var checkUpdates = Prefs.bool("updates.daily", true) { didSet { set(checkUpdates, "updates.daily") } }
    var checkedDay = Prefs.text("updates.day", "") { didSet { set(checkedDay, "updates.day") } }
    /// Tag of a newer version, such as 2.0.1-b14.
    var newVersion = Prefs.text("updates.found", "") { didSet { set(newVersion, "updates.found") } }

    // Flags
    var welcomed = Prefs.bool("onboard.checked", false) { didSet { set(welcomed, "onboard.checked") } }
    var seenAwards: [String] = Prefs.d.stringArray(forKey: "awards.seen.v2") ?? [] { didSet { set(seenAwards, "awards.seen.v2") } }
    var awardsReady = Prefs.bool("awards.ready.v2", false) { didSet { set(awardsReady, "awards.ready.v2") } }
    var autoBackup = Prefs.bool("backup.auto", true) { didSet { set(autoBackup, "backup.auto") } }
    var recentIcons: [String] = Prefs.d.stringArray(forKey: "icons.recent") ?? [] { didSet { set(recentIcons, "icons.recent") } }
    var version = Prefs.text("app.version", "") { didSet { set(version, "app.version") } }

    private init() { Lang.english = english }

    var fontDesign: Font.Design {
        switch font {
        case "rounded": return .rounded
        case "serif": return .serif
        case "mono": return .monospaced
        default: return .default
        }
    }
}
