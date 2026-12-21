import Foundation
import SwiftUI

// Состояние связи с компьютером, синхронизация и обновления
@MainActor
final class SyncService: ObservableObject {
    @Published var host: String { didSet { UserDefaults.standard.set(host, forKey: "pc.host") } }
    @Published var code: String { didSet { UserDefaults.standard.set(code, forKey: "pc.code") } }
    @Published var repo: String { didSet { UserDefaults.standard.set(repo, forKey: "gh.repo") } }
    @Published private(set) var pc: PCInfo? = nil
    @Published private(set) var online = false
    @Published private(set) var busy = false
    @Published private(set) var scanning = false
    @Published private(set) var found: [PCInfo] = []
    @Published var message = ""
    @Published var messageIsError = false
    @Published var pushOffered = false
    @Published var update: UpdateInfo? = nil
    @Published private(set) var downloaded: URL? = nil
    @Published private(set) var checkingUpdate = false
    @Published var pendingFile: URL? = nil

    // автосинхронизация: off — вручную, open — при открытии и сворачивании, live — сразу после каждого изменения
    @Published var mode: String { didSet { UserDefaults.standard.set(mode, forKey: "sync.mode") } }
    @Published private(set) var autoStatus = ""
    @Published private(set) var autoBusy = false
    private var lastPCStamp: String {
        get { UserDefaults.standard.string(forKey: "sync.pcStamp") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "sync.pcStamp") }
    }
    var syncedOnce: Bool {
        get { UserDefaults.standard.bool(forKey: "sync.once") }
        set { UserDefaults.standard.set(newValue, forKey: "sync.once") }
    }

    static let modes = ["off", "open", "live"]
    static func modeTitle(_ m: String) -> String {
        switch m {
        case "open": return tr("При открытии", "Opening")
        case "live": return tr("Сразу", "Immediately")
        default: return tr("Вручную", "Manual")
        }
    }

    private var polling = false
    private var handledPush: String {
        get { UserDefaults.standard.string(forKey: "pc.handledPush") ?? "0" }
        set { UserDefaults.standard.set(newValue, forKey: "pc.handledPush") }
    }

    init() {
        host = UserDefaults.standard.string(forKey: "pc.host") ?? ""
        code = UserDefaults.standard.string(forKey: "pc.code") ?? ""
        repo = UserDefaults.standard.string(forKey: "gh.repo") ?? ""
        mode = UserDefaults.standard.string(forKey: "sync.mode") ?? "live"
    }

    var autoOn: Bool { mode != "off" && paired && syncedOnce }

    var paired: Bool { !host.isEmpty && code.count == 6 }

    var pcTitle: String { pc?.name ?? (host.isEmpty ? tr("Компьютер не выбран", "Computer not selected") : host) }

    private func say(_ text: String, error: Bool = false) {
        message = text
        messageIsError = error
    }

    // MARK: поиск

    func scan() async {
        if scanning { return }
        scanning = true
        say(tr("Ищу компьютер в сети…", "Looking for a computer online..."))
        let list = await PCClient.scan()
        found = list
        scanning = false
        if list.isEmpty {
            say(tr("Не нашёл. Открой Project A на компьютере (Настройки → iPhone) и проверь, что вы в одной сети.", "I didn't. Open \\A on the computer (Construction \\iPhone) and check that you're on the same network."), error: true)
        } else if list.count == 1 {
            choose(list[0])
            say(tr("Нашёл: \(list[0].name)","Found: \(list[0].name)"))
        } else {
            say(tr("Нашёл компьютеров: \(list.count). Выбери свой.","Found \(list.count) computers. Choose yours."))
        }
    }

    func choose(_ info: PCInfo) {
        host = info.host
        pc = info
        online = true
    }

    // тихая проверка связи — раз в несколько секунд, пока приложение открыто
    func poll() async {
        if polling || host.isEmpty || busy { return }
        polling = true
        let info = await PCClient.hello(host: host, timeout: 2)
        polling = false
        if let info = info {
            pc = info
            online = true
            if paired && info.push != "0" && !info.push.isEmpty && info.push != handledPush && !pushOffered {
                pushOffered = true
            }
        } else {
            online = false
        }
    }

    // MARK: автосинхронизация

    // сначала отправить изменения iPhone, потом забрать изменения компьютера
    func autoSync(_ store: DataStore, pushOnly: Bool = false) async {
        guard autoOn, !busy, !autoBusy else { return }
        autoBusy = true
        defer { autoBusy = false }
        guard let info = await PCClient.hello(host: host, timeout: 2.5) else {
            online = false
            autoStatus = tr("компьютер не в сети", "computer off-line")
            return
        }
        pc = info
        online = true
        if info.stamp.isEmpty {
            // старая версия на компьютере: она не умеет автосинхронизацию
            autoStatus = tr("обнови Project A на компьютере до 5.5 — тогда заработает автосинхронизация", "New Prog A on a computer up to 5.5 will then autosynchronize")
            if info.push != "0" && !info.push.isEmpty && info.push != handledPush && !pushOffered { pushOffered = true }
            return
        }
        if !info.auto {
            autoStatus = tr("на компьютере выключена автосинхронизация", "Autosynchronization off-line on computer")
            if info.push != "0" && !info.push.isEmpty && info.push != handledPush && !pushOffered { pushOffered = true }
            return
        }
        let pcChanged = !info.stamp.isEmpty && info.stamp != lastPCStamp
        if !store.changedFiles.isEmpty {
            do {
                let sentRevision = store.revision
                let answer = try await PCClient.push(host: host, code: code, bundle: store.makeBundle(device: "iPhone", auto: true))
                if store.revision == sentRevision { store.markPushed() }
                let stamp = PCClient.keyValues(answer)["stamp"] ?? ""
                if !pcChanged && !stamp.isEmpty { lastPCStamp = stamp }
            } catch {
                autoStatus = error.localizedDescription
                return
            }
        }
        if (pcChanged || lastPCStamp.isEmpty) && !pushOnly {
            do {
                let text = try await PCClient.pull(host: host, code: code)
                if !store.changedFiles.isEmpty { return }   // пока качали, на iPhone что-то отметили — заберём в следующий раз
                try store.applyBundle(text, mergeDay: true)
                if let stamp = DataStore.parseBundle(text)?.meta["stamp"] { lastPCStamp = stamp }
                if info.push != "0" { handledPush = info.push }
                pushOffered = false
            } catch {
                autoStatus = error.localizedDescription
                return
            }
        }
        autoStatus = tr("синхронизировано в ", "Synchronized to ") + Days.timeString(Date())
    }

    // полный сброс: забыть компьютер, код и все настройки связи
    func resetAll() {
        host = ""
        code = ""
        repo = ""
        mode = "live"
        pc = nil
        online = false
        found = []
        message = ""
        messageIsError = false
        pushOffered = false
        update = nil
        downloaded = nil
        pendingFile = nil
        autoStatus = ""
        lastPCStamp = ""
        syncedOnce = false
        handledPush = "0"
    }

    func declinePush() {
        if let p = pc?.push { handledPush = p }
        pushOffered = false
    }

    // MARK: синхронизация

    func pull(_ store: DataStore) async {
        guard paired else {
            say(tr("Сначала найди компьютер и введи код", "First, find the computer and enter the code"), error: true)
            return
        }
        busy = true
        say(tr("Загружаю с компьютера…", "I'm downloading it from the computer..."))
        do {
            let text = try await PCClient.pull(host: host, code: code)
            let from = try store.applyBundle(text, mergeDay: true)
            if let stamp = DataStore.parseBundle(text)?.meta["stamp"] { lastPCStamp = stamp }
            syncedOnce = true
            if let p = pc?.push { handledPush = p }
            pushOffered = false
            let source = from.isEmpty ? tr("компьютера","computer") : from
            say(tr("Готово: данные с \(source) загружены","Imported data from \(source)"))
        } catch {
            say(error.localizedDescription, error: true)
        }
        busy = false
    }

    func push(_ store: DataStore) async {
        guard paired else {
            say(tr("Сначала найди компьютер и введи код", "First, find the computer and enter the code"), error: true)
            return
        }
        if store.changedFiles.isEmpty {
            say(tr("На iPhone нет новых изменений — отправлять нечего", "There's no new change on iPhone. There's nothing to send."))
            return
        }
        busy = true
        say(tr("Отправляю на компьютер…", "I'm sending it to a computer..."))
        do {
            let sentRevision = store.revision
            let answer = try await PCClient.push(host: host, code: code, bundle: store.makeBundle(device: "iPhone"))
            if store.revision == sentRevision { store.markPushed() }
            if let stamp = PCClient.keyValues(answer)["stamp"], !stamp.isEmpty, pc?.stamp == lastPCStamp { lastPCStamp = stamp }
            syncedOnce = true
            say(tr("Готово: компьютер обновлён (копия старых данных сохранена там)", "Ready: Computer updated (copy of old data stored there)"))
        } catch {
            say(error.localizedDescription, error: true)
        }
        busy = false
    }

    // MARK: файлы

    func exportFile(_ store: DataStore) -> URL? {
        let name = "ProjectA-iPhone-\(Days.key(Date())).pab"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do {
            try store.makeBundle(device: "iPhone").write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            say(tr("Не удалось создать файл: \(error.localizedDescription)","Could not create file: \(error.localizedDescription)"), error: true)
            return nil
        }
    }

    func importFile(_ url: URL, _ store: DataStore) {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            guard let text = String(data: data, encoding: .utf8) else { throw SyncError.message(tr("Файл не читается", "File not read")) }
            let from = try store.applyBundle(text)
            say(tr("Данные из файла загружены", "File data downloaded") + (from.isEmpty ? "" : " (\(from))"))
        } catch {
            say(error.localizedDescription, error: true)
        }
    }

    // MARK: обновления

    func checkUpdates(fromGitHub: Bool) async {
        if checkingUpdate { return }
        checkingUpdate = true
        downloaded = nil
        say(fromGitHub ? tr("Проверяю GitHub…", "Checking GitHub…") : tr("Спрашиваю компьютер…", "I'm asking the computer..."))
        do {
            let info: UpdateInfo?
            if fromGitHub {
                info = try await PCClient.updateFromGitHub(repo: repo)
            } else {
                guard paired else { throw SyncError.message(tr("Сначала подключи компьютер", "First, plug in the computer.")) }
                info = try await PCClient.updateFromPC(host: host, code: code)
            }
            if let info = info, AppInfo.isNewer(info.version, info.build, than: AppInfo.version, AppInfo.build) {
                update = info
                say(tr("Есть новая версия \(info.version)","Version \(info.version) available") + (info.build > 0 ? tr(" (сборка \(info.build))"," (build \(info.build))") : ""))
            } else {
                update = nil
                say(info == nil ? (fromGitHub ? tr("На GitHub нет сборки .ipa", "No IPA build found on GitHub") : tr("На компьютере не выбрано обновление", "No update selected on the computer")) : tr("У тебя последняя версия \(AppInfo.label)","You have the latest version \(AppInfo.label)"))
            }
        } catch {
            say(error.localizedDescription, error: true)
        }
        checkingUpdate = false
    }

    func downloadUpdate() async {
        guard let info = update else { return }
        checkingUpdate = true
        say(tr("Скачиваю \(info.version)…","Downloading \(info.version)…"))
        do {
            downloaded = try await PCClient.download(info, code: code)
            say(tr("Скачано. Нажми «Установить» и выбери AltStore", "Swing, press \"Set\" and pick \"At St."))
        } catch {
            say(error.localizedDescription, error: true)
        }
        checkingUpdate = false
    }
}
