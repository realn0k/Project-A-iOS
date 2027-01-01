import Foundation
import SwiftUI

/// Exchange with Project A for Windows over the local network. The protocol is the one version 1
/// used, see docs/FORMATS.md.
@Observable
final class Sync {
    static let shared = Sync()

    struct Hello {
        var name = "", app = "", changed = "", push = "", update = "", build = "", stamp = "", auto = ""
    }

    struct Found: Identifiable, Hashable {
        var host: String
        var name: String
        var id: String { host }
    }

    enum Failure: LocalizedError {
        case address, silent, code, strange, http(Int), empty

        var errorDescription: String? {
            switch self {
            case .address: return L("Неверный адрес компьютера", "Wrong computer address")
            case .silent: return L("Компьютер не отвечает. Проверь, что Project A открыт и вы в одной сети.", "The computer does not answer. Check that Project A is open and both are on one network.")
            case .code: return L("Неверный код. Код на компьютере: Настройки → iPhone.", "Wrong code. See Settings → iPhone on the computer.")
            case .strange: return L("Странный ответ компьютера", "Unexpected answer from the computer")
            case .http(let n): return L("Ошибка \(n)", "Error \(n)")
            case .empty: return L("Данные не найдены", "No data found")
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
    /// The computer asks to load its data, but automatic exchange is off there.
    var offer = false
    @ObservationIgnored private var loop: Task<Void, Never>?

    private var prefs: Prefs { .shared }
    private var store: Store { .shared }
    var ready: Bool { !prefs.pcHost.isEmpty && !prefs.pcCode.isEmpty }
    var pending: Bool { !store.changedFiles.isEmpty }

    // MARK: Requests

    private func request(_ path: String, host: String? = nil, timeout: Double = 30) throws -> URLRequest {
        let h = (host ?? prefs.pcHost).trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "http://", with: "").trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !h.isEmpty, let url = URL(string: "http://\(h.contains(":") ? h : "\(h):\(Sync.port)")\(path)") else { throw Failure.address }
        var r = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        r.setValue(prefs.pcCode.trimmingCharacters(in: .whitespaces), forHTTPHeaderField: "X-ProjectA-Code")
        r.setValue("iPhone", forHTTPHeaderField: "X-ProjectA-Device")
        return r
    }

    private func send(_ r: URLRequest, body: Data? = nil) async throws -> Data {
        let data: Data, response: URLResponse
        do {
            if let body { (data, response) = try await URLSession.shared.upload(for: r, from: body) } else { (data, response) = try await URLSession.shared.data(for: r) }
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw Failure.silent
        }
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 || code == 403 { throw Failure.code }
        guard code == 200 else { throw Failure.http(code) }
        return data
    }

    private func hello(host: String? = nil, timeout: Double = 2.5) async throws -> Hello {
        let text = String(decoding: try await send(request("/pa/hello", host: host, timeout: timeout)), as: UTF8.self)
        guard text.hasPrefix("PROJECTA") else { throw Failure.strange }
        let v = Backup.keyValues(text)
        return Hello(name: v["name"] ?? "", app: v["app"] ?? "", changed: v["changed"] ?? "", push: v["push"] ?? "", update: v["update"] ?? "",
                     build: v["build"] ?? "", stamp: v["stamp"] ?? "", auto: v["auto"] ?? "")
    }

    // MARK: Automatic exchange

    /// Runs while the app is on screen.
    func start() {
        loop?.cancel()
        guard ready, prefs.syncMode != "off" else { return }
        loop = Task { @MainActor [weak self] in
            var quietFor = 0
            while !Task.isCancelled {
                guard let self else { return }
                let ok = await self.tick()
                if self.prefs.syncMode != "live" { return }
                quietFor = ok ? 0 : min(quietFor + 1, 6)
                try? await Task.sleep(for: .seconds(ok ? 3 : 3 + quietFor * 4))
            }
        }
    }

    func stop() { loop?.cancel(); loop = nil }

    /// One last exchange when the app is closed.
    func leaving() async {
        guard ready, prefs.syncMode != "off", prefs.syncOnce, pending else { return }
        _ = await tick()
    }

    @MainActor
    private func tick() async -> Bool {
        guard !busy else { return true }
        do {
            let h = try await hello()
            pc = h
            guard prefs.syncOnce else {
                set(L("Один раз загрузи или отправь данные кнопкой — дальше всё пойдёт само", "Load or send once with a button, then it goes by itself"), false)
                return true
            }
            if h.stamp.isEmpty {
                set(L("Обнови Project A на компьютере до 5.5 — тогда заработает автосинхронизация", "Update Project A on the computer to 5.5 for automatic exchange"), false)
                return true
            }
            if h.auto == "0" {
                set(L("На компьютере выключена автосинхронизация", "Automatic exchange is off on the computer"), false)
                if !h.push.isEmpty, h.push != "0", h.push != prefs.handledPush { prefs.handledPush = h.push; offer = true }
                return true
            }
            if pending { try await push(auto: true) } else if h.stamp != prefs.pcStamp { try await pull() }
            set(L("Синхронизировано в \(Clock.text(Clock.minutes(of: Date())))", "In sync at \(Clock.text(Clock.minutes(of: Date())))"), true)
            return true
        } catch {
            pc = nil
            set((error as? Failure)?.errorDescription ?? L("Компьютер не в сети", "The computer is offline"), false)
            return false
        }
    }

    private func set(_ text: String, _ ok: Bool) {
        if status != text { status = text }
        if good != ok { good = ok }
    }

    // MARK: Steps

    @MainActor
    private func pull() async throws {
        busy = true
        defer { busy = false }
        let text = String(decoding: try await send(request("/pa/data")), as: UTF8.self)
        guard let content = Backup.parse(text) else { throw Failure.strange }
        guard !content.files.isEmpty else { throw Failure.empty }
        store.apply(content, fromComputer: true)
        prefs.pcStamp = content.meta["stamp"] ?? prefs.pcStamp
        prefs.lastPull = Backup.stamp(Date())
        prefs.syncOnce = true
    }

    @MainActor
    private func push(auto: Bool) async throws {
        busy = true
        defer { busy = false }
        let before = store.revision
        var r = try request("/pa/data")
        r.httpMethod = "POST"
        r.setValue("text/plain; charset=utf-8", forHTTPHeaderField: "Content-Type")
        let reply = Backup.keyValues(String(decoding: try await send(r, body: Data(store.exchangeText(auto: auto).utf8)), as: UTF8.self))
        if let stamp = reply["stamp"], !stamp.isEmpty { prefs.pcStamp = stamp }
        // Changes made while sending go next time.
        if store.revision == before { store.markSent() }
        prefs.syncOnce = true
    }

    /// "Load" button.
    @MainActor
    func pullNow() async {
        await manual(L("Загружаю с компьютера…", "Loading from the computer…"), L("Готово: данные загружены", "Done: data loaded")) { try await self.pull() }
    }

    /// "Send" button.
    @MainActor
    func pushNow() async {
        guard pending else {
            Snack.shared.show(L("Новых изменений нет — отправлять нечего", "Nothing new to send"), icon: "checkmark.circle.fill")
            return
        }
        await manual(L("Отправляю на компьютер…", "Sending to the computer…"), L("Готово: компьютер обновлён", "Done: the computer is up to date")) { try await self.push(auto: false) }
    }

    @MainActor
    private func manual(_ doing: String, _ done: String, _ work: () async throws -> Void) async {
        guard ready else { return set(L("Сначала найди компьютер и введи код", "Find the computer and enter the code first"), false) }
        set(doing, false)
        do {
            try await work()
            set(done, true)
            Haptic.success()
            Snack.shared.show(done)
            start()
        } catch {
            set((error as? Failure)?.errorDescription ?? error.localizedDescription, false)
            Haptic.warning()
        }
    }

    func sendIcon(_ png: Data) async -> String {
        do {
            var r = try request("/pa/icon")
            r.httpMethod = "POST"
            r.setValue("image/png", forHTTPHeaderField: "Content-Type")
            _ = try await send(r, body: png)
            return L("Иконка отправлена на компьютер", "The icon was sent to the computer")
        } catch {
            return (error as? Failure)?.errorDescription ?? error.localizedDescription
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
                    // A wrong code still means that the program is there.
                    do {
                        let h = try await self.hello(host: host, timeout: 2)
                        return Found(host: host, name: h.name)
                    } catch Failure.code {
                        return Found(host: host, name: "")
                    } catch {
                        return nil
                    }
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
        var url: URL
    }

    /// Latest release of the user's GitHub repository with an `.ipa` inside.
    func checkGitHub() async -> Result<Update, Error> {
        struct Release: Decodable {
            struct Asset: Decodable { var name: String; var browser_download_url: String }
            var tag_name: String
            var assets: [Asset]
        }
        let repo = prefs.githubRepo.trimmingCharacters(in: .whitespaces)
        do {
            guard repo.split(separator: "/").count == 2, let url = URL(string: "https://api.github.com/repos/\(repo)/releases/latest") else { throw Failure.address }
            let (data, response) = try await URLSession.shared.data(from: url)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard code == 200 else { throw Failure.http(code) }
            let r = try JSONDecoder().decode(Release.self, from: data)
            guard let asset = r.assets.first(where: { $0.name.hasSuffix(".ipa") }), let link = URL(string: asset.browser_download_url) else { throw Failure.empty }
            return .success(Update(version: r.tag_name, url: link))
        } catch {
            return .failure(error)
        }
    }

    /// Build chosen on the computer. nil when there is none.
    func checkComputer() async -> Result<String?, Error> {
        do {
            let v = Backup.keyValues(String(decoding: try await send(request("/pa/update")), as: UTF8.self))
            return .success("\(v["version"] ?? "?") (\(v["build"] ?? "?"))")
        } catch Failure.http(404) {
            return .success(nil)
        } catch {
            return .failure(error)
        }
    }

    func downloadFromComputer() async throws -> URL {
        let data = try await send(request("/pa/update.ipa", timeout: 300))
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ProjectA.ipa")
        try data.write(to: url, options: .atomic)
        return url
    }
}
