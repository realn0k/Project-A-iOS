import Foundation
import SwiftUI

/// Exchange with Project A for Windows over the local network. The protocol is the one version 1
/// used, see docs/FORMATS.md.
@Observable
final class Sync {
    static let shared = Sync()

    /// What the computer says about itself.
    struct Hello {
        var name = "", app = "", stamp = ""
        /// Grows when the user presses "send to the phone" on the computer.
        var push = "0"
        var auto = true
        var asks: Bool { !push.isEmpty && push != "0" }
    }

    struct Found: Identifiable, Hashable {
        var host: String
        var name: String
        var id: String { host }
    }

    enum Failure: LocalizedError {
        case address, silent, code, strange, empty, repository
        /// Status and the words of the server.
        case http(Int, String)

        var errorDescription: String? {
            switch self {
            case .address: return L("Неверный адрес компьютера", "Wrong computer address")
            case .silent: return L("Компьютер не отвечает. Проверь, что Project A открыт и вы в одной сети.", "The computer does not answer. Check that Project A is open and both are on one network.")
            case .code: return L("Неверный код. Код на компьютере: Настройки → iPhone.", "Wrong code. See Settings → iPhone on the computer.")
            case .strange: return L("Странный ответ компьютера", "Unexpected answer from the computer")
            case .empty: return L("Данные не найдены", "No data found")
            case .repository: return L("Укажи репозиторий в виде «имя/репозиторий»", "Enter the repository as “name/repository”")
            case .http(let n, let text): return text.isEmpty || text.hasPrefix("<") || text.hasPrefix("{") ? L("Ошибка \(n)", "Error \(n)") : text
            }
        }
    }

    static let port = 47800

    private(set) var status = ""
    private(set) var good = false
    private(set) var busy = false
    private(set) var pc: Hello?
    private(set) var found: [Found] = []
    private(set) var scanning = false
    /// The computer asks to load its data, and nothing did it by itself.
    var offer = false
    @ObservationIgnored private var loop: Task<Void, Never>?

    private var prefs: Prefs { .shared }
    private var store: Store { .shared }
    private var code: String { prefs.pcCode.filter { !$0.isWhitespace } }
    /// The code of the computer has six digits.
    var ready: Bool { !prefs.pcHost.isEmpty && code.count == 6 }
    /// Automatic exchange starts after the first one by hand, so nothing is replaced by surprise.
    private var automatic: Bool { ready && prefs.syncMode != "off" && prefs.syncOnce }
    var pending: Bool { !store.changedFiles.isEmpty }

    // MARK: Requests

    /// `open` requests go without the code: a search asks every device of the network.
    private func request(_ path: String, host: String? = nil, open: Bool = false, timeout: Double = 60) throws -> URLRequest {
        let h = (host ?? prefs.pcHost).trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "http://", with: "").trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !h.isEmpty, let url = URL(string: "http://\(h.contains(":") ? h : "\(h):\(Sync.port)")\(path)") else { throw Failure.address }
        var r = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        if !open { r.setValue(code, forHTTPHeaderField: "X-ProjectA-Code") }
        r.setValue("iPhone", forHTTPHeaderField: "X-ProjectA-Device")
        return r
    }

    private func send(_ r: URLRequest, body: Data? = nil) async throws -> Data {
        let data: Data, response: URLResponse
        do {
            if let body { (data, response) = try await URLSession.shared.upload(for: r, from: body) } else { (data, response) = try await URLSession.shared.data(for: r) }
        } catch {
            if Task.isCancelled { throw CancellationError() }
            throw Failure.silent
        }
        try check(response, data)
        return data
    }

    private func check(_ response: URLResponse, _ data: Data = Data()) throws {
        let n = (response as? HTTPURLResponse)?.statusCode ?? 0
        if n == 401 { throw Failure.code }
        if n != 200 { throw Failure.http(n, String(decoding: data.prefix(200), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)) }
    }

    private func hello(host: String? = nil, timeout: Double = 2.5) async throws -> Hello {
        let text = String(decoding: try await send(request("/pa/hello", host: host, open: true, timeout: timeout)), as: UTF8.self)
        guard text.hasPrefix("PROJECTA") else { throw Failure.strange }
        let v = Backup.keyValues(text)
        return Hello(name: v["name"] ?? "", app: v["app"] ?? "", stamp: v["stamp"] ?? "", push: v["push"] ?? "0", auto: v["auto"] != "0")
    }

    // MARK: Automatic exchange

    /// Runs while the app is on screen. Without automatic exchange it only asks how the computer is.
    func start() {
        loop?.cancel()
        loop = nil
        guard !prefs.pcHost.isEmpty else { return }
        loop = Task { @MainActor [weak self] in
            var first = true, misses = 0
            while !Task.isCancelled {
                guard let self else { return }
                let live = self.prefs.syncMode == "live"
                let ok = await self.visit(exchange: live || first && self.prefs.syncMode == "open")
                first = false
                misses = ok ? 0 : min(misses + 1, 6)
                var left = (live ? 3.0 : 6.0) + Double(misses) * 4
                while left > 0 && !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(min(1.5, left)))
                    left -= 1.5
                    // A change made here does not wait for its turn.
                    if live && ok && self.pending && self.automatic { break }
                }
            }
        }
    }

    func stop() {
        loop?.cancel()
        loop = nil
    }

    /// One last push when the app is closed.
    @MainActor
    func leaving() async {
        let old = loop
        loop = nil
        old?.cancel()
        _ = await old?.value
        if automatic && pending { _ = await visit(exchange: true, pushOnly: true) }
    }

    /// Pull to refresh. Unsent changes go first, so nothing is lost.
    @MainActor
    func refresh() async { if automatic { _ = await visit(exchange: true) } }

    /// False when the computer could not be reached.
    @MainActor
    private func visit(exchange: Bool, pushOnly: Bool = false) async -> Bool {
        guard !busy else { return true }
        do {
            let h = try await hello()
            guard !busy else { return true }
            pc = h
            if !ready {
                set(L("Введи код с компьютера: шесть цифр", "Enter the six digits of the code from the computer"), false)
            } else if h.stamp.isEmpty {
                set(L("Обнови Project A на компьютере до 5.5 — тогда заработает автосинхронизация", "Update Project A on the computer to 5.5 for automatic exchange"), false)
            } else if prefs.syncMode == "off" {
                set(L("Компьютер на связи", "The computer is online"), true)
            } else if !prefs.syncOnce {
                set(L("Один раз загрузи или отправь данные кнопкой — дальше всё пойдёт само", "Load or send once with a button, then it goes by itself"), false)
            } else if !h.auto {
                set(L("На компьютере выключена автосинхронизация", "Automatic exchange is off on the computer"), false)
            } else if exchange {
                busy = true
                defer { busy = false }
                try await trade(h, pushOnly: pushOnly)
            } else if !good {
                set(L("Компьютер на связи", "The computer is online"), true)
            }
            let asks = ready && h.asks && h.push != prefs.handledPush
            if offer != asks { offer = asks }
            return true
        } catch is CancellationError {
            return true
        } catch {
            if case Failure.silent = error { pc = nil }
            set(pc == nil ? L("Компьютер не в сети", "The computer is offline") : text(error), false)
            return false
        }
    }

    /// First what changed here, then what changed there.
    @MainActor
    private func trade(_ h: Hello, pushOnly: Bool) async throws {
        let news = h.stamp != prefs.pcStamp
        if pending { try await push(auto: true, keepStamp: news) }
        if news && !pushOnly {
            let content = try await download()
            // Something was ticked meanwhile: it goes first, the rest comes next time.
            if pending { return }
            take(content, h)
            if h.asks { prefs.handledPush = h.push }
        } else if !news && !pending && h.asks {
            prefs.handledPush = h.push
        }
        set(L("Синхронизировано в \(Clock.text(Clock.minutes(of: Date())))", "In sync at \(Clock.text(Clock.minutes(of: Date())))"), true)
    }

    private func text(_ error: Error) -> String { (error as? Failure)?.errorDescription ?? error.localizedDescription }

    private func set(_ text: String, _ ok: Bool) {
        if status != text { status = text }
        if good != ok { good = ok }
    }

    // MARK: Steps

    @MainActor
    private func download() async throws -> Backup.Content {
        guard let content = Backup.parse(String(decoding: try await send(request("/pa/data")), as: UTF8.self)) else { throw Failure.strange }
        guard !content.files.isEmpty else { throw Failure.empty }
        return content
    }

    @MainActor
    private func take(_ content: Backup.Content, _ h: Hello) {
        store.apply(content, fromComputer: true)
        // Without a stamp the same data would be loaded again every three seconds.
        prefs.pcStamp = content.meta["stamp"] ?? h.stamp
        prefs.lastPull = Backup.stamp(Date())
        prefs.syncOnce = true
        offer = false
    }

    /// `keepStamp`: the computer has news, so its old mark stays and they are loaded afterwards.
    @MainActor
    private func push(auto: Bool, keepStamp: Bool) async throws {
        let before = store.revision
        var r = try request("/pa/data", timeout: 120)
        r.httpMethod = "POST"
        r.setValue("text/plain; charset=utf-8", forHTTPHeaderField: "Content-Type")
        let reply = Backup.keyValues(String(decoding: try await send(r, body: Data(store.exchangeText(auto: auto).utf8)), as: UTF8.self))
        // Changes made while sending go next time.
        if store.revision == before { store.markSent() }
        if !keepStamp, let stamp = reply["stamp"], !stamp.isEmpty { prefs.pcStamp = stamp }
        prefs.syncOnce = true
    }

    /// "Load" button.
    @MainActor
    func pullNow() async {
        await manual(L("Загружаю с компьютера…", "Loading from the computer…"), L("Готово: данные загружены", "Done: data loaded")) {
            let h = try await self.hello()
            self.pc = h
            self.take(try await self.download(), h)
            if h.asks { self.prefs.handledPush = h.push }
        }
    }

    /// "Send" button.
    @MainActor
    func pushNow() async {
        guard pending else {
            Snack.shared.show(L("Новых изменений нет — отправлять нечего", "Nothing new to send"), icon: "checkmark.circle.fill")
            return
        }
        await manual(L("Отправляю на компьютер…", "Sending to the computer…"), L("Готово: компьютер обновлён", "Done: the computer is up to date")) {
            let h = try await self.hello()
            self.pc = h
            try await self.push(auto: false, keepStamp: h.stamp != self.prefs.pcStamp)
        }
    }

    /// "Not now" on the offer of the computer.
    func decline() {
        if let pc { prefs.handledPush = pc.push }
        offer = false
    }

    @MainActor
    private func manual(_ doing: String, _ done: String, _ work: () async throws -> Void) async {
        guard ready else { return set(L("Сначала найди компьютер и введи код", "Find the computer and enter the code first"), false) }
        // The round that is running now is quick.
        for _ in 0..<40 where busy { try? await Task.sleep(for: .milliseconds(150)) }
        guard !busy else { return }
        busy = true
        set(doing, false)
        do {
            try await work()
            set(done, true)
            Haptic.success()
            Snack.shared.show(done)
        } catch {
            set(text(error), false)
            Haptic.warning()
        }
        busy = false
        start()
    }

    func sendIcon(_ png: Data) async -> String {
        do {
            var r = try request("/pa/icon")
            r.httpMethod = "POST"
            r.setValue("image/png", forHTTPHeaderField: "Content-Type")
            let answer = String(decoding: try await send(r, body: png), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            return answer.count < 4 ? L("Иконка отправлена на компьютер", "The icon was sent to the computer") : answer
        } catch {
            return text(error)
        }
    }

    // MARK: Search

    /// Asks every address of the local networks at once.
    @MainActor
    func scan() async {
        guard !scanning else { return }
        scanning = true
        found = []
        defer { scanning = false }
        let hosts = Sync.neighbours()
        await withTaskGroup(of: Found?.self) { group in
            var next = hosts.makeIterator()
            func add() {
                guard let host = next.next() else { return }
                group.addTask {
                    guard let h = try? await self.hello(host: host, timeout: 2) else { return nil }
                    return Found(host: host, name: h.name)
                }
            }
            for _ in 0..<48 { add() }
            for await one in group {
                if let one { found.append(one) }
                add()
            }
        }
        if found.count == 1 { prefs.pcHost = found[0].host }
        set(found.isEmpty ? L("Не нашёл. Открой Project A на компьютере (Настройки → iPhone) и проверь, что вы в одной сети.", "Not found. Open Project A on the computer (Settings → iPhone) and check the network.")
            : L("Нашёл: \(found.count)", "Found: \(found.count)"), !found.isEmpty)
    }

    /// Addresses next to this phone on Wi-Fi, cable and hotspot.
    private static func neighbours() -> [String] {
        var out: [String] = []
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return [] }
        defer { freeifaddrs(list) }
        var item = list
        while let i = item {
            defer { item = i.pointee.ifa_next }
            guard let address = i.pointee.ifa_addr, address.pointee.sa_family == UInt8(AF_INET) else { continue }
            let name = String(cString: i.pointee.ifa_name)
            guard name.hasPrefix("en") || name.hasPrefix("bridge") || name.hasPrefix("ap") else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(address, socklen_t(address.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 else { continue }
            let own = String(cString: host)
            let p = own.components(separatedBy: ".")
            guard p.count == 4, p[0] != "169" else { continue }
            for n in 1...254 {
                let a = "\(p[0]).\(p[1]).\(p[2]).\(n)"
                if a != own && !out.contains(a) { out.append(a) }
            }
        }
        return out
    }

    // MARK: Updates

    struct Update {
        var version: String
        var build: Int
        var size: Int
        /// nil when the file is on the computer.
        var url: URL?

        var title: String { build > 0 ? "\(version) (\(build))" : version }
        var isNewer: Bool { AppInfo.isNewer(version, build) }
    }

    /// Latest release of the GitHub repository with an `.ipa` inside.
    func checkGitHub() async -> Result<Update, Error> {
        struct Release: Decodable {
            struct Asset: Decodable { var name: String; var browser_download_url: String; var size: Int }
            var tag_name: String
            var assets: [Asset]
        }
        let repo = prefs.githubRepo.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "https://github.com/", with: "").trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        do {
            guard repo.split(separator: "/").count == 2, let url = URL(string: "https://api.github.com/repos/\(repo)/releases/latest") else { throw Failure.repository }
            var ask = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
            ask.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            let (data, response) = try await URLSession.shared.data(for: ask)
            try check(response)
            let r = try JSONDecoder().decode(Release.self, from: data)
            guard let asset = r.assets.first(where: { $0.name.lowercased().hasSuffix(".ipa") }), let link = URL(string: asset.browser_download_url) else { throw Failure.http(404, "") }
            let (version, build) = AppInfo.parse(tag: r.tag_name)
            return .success(Update(version: version, build: build, size: asset.size, url: link))
        } catch {
            return .failure(error)
        }
    }

    /// Once a day, so a new version does not go unnoticed.
    @MainActor
    func dailyCheck() async {
        guard prefs.checkUpdates, prefs.checkedDay != Day.today.key, case .success(let u) = await checkGitHub() else { return }
        prefs.checkedDay = Day.today.key
        prefs.newVersion = u.isNewer ? "\(u.version)-b\(u.build)" : ""
    }

    /// Version found by the last check, while it is not installed.
    var waiting: String? {
        guard !prefs.newVersion.isEmpty else { return nil }
        let (version, build) = AppInfo.parse(tag: prefs.newVersion)
        return AppInfo.isNewer(version, build) ? version : nil
    }

    /// Build chosen on the computer. nil when there is none.
    func checkComputer() async -> Result<Update?, Error> {
        do {
            let v = Backup.keyValues(String(decoding: try await send(request("/pa/update", timeout: 10)), as: UTF8.self))
            guard let version = v["version"], !version.isEmpty else { return .success(nil) }
            return .success(Update(version: version, build: Int(v["build"] ?? "") ?? 0, size: Int(v["size"] ?? "") ?? 0))
        } catch Failure.http(404, _) {
            return .success(nil)
        } catch {
            return .failure(error)
        }
    }

    /// Saves the file to Files → Project A → Updates.
    func download(_ u: Update) async throws -> URL {
        let ask = try u.url.map { URLRequest(url: $0, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 120) } ?? request("/pa/update.ipa", timeout: 120)
        let (file, response) = try await URLSession.shared.download(for: ask)
        try check(response)
        let target = Disk.updates.appendingPathComponent("ProjectA-\(u.version)\(u.build > 0 ? "-b\(u.build)" : "").ipa")
        try? FileManager.default.removeItem(at: target)
        try FileManager.default.moveItem(at: file, to: target)
        return target
    }
}

extension AppInfo {
    /// `v2.0.1-b14` → 2.0.1 and 14.
    static func parse(tag: String) -> (version: String, build: Int) {
        let p = (tag.lowercased().hasPrefix("v") ? String(tag.dropFirst()) : tag).components(separatedBy: "-b")
        return (p[0], p.count > 1 ? Int(p[1]) ?? 0 : 0)
    }

    static func isNewer(_ other: String, _ otherBuild: Int) -> Bool {
        let a = other.split(separator: ".").map { Int($0) ?? 0 }, b = version.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(a.count, b.count) {
            let x = i < a.count ? a[i] : 0, y = i < b.count ? b[i] : 0
            if x != y { return x > y }
        }
        return otherBuild > (Int(build) ?? 0)
    }
}
