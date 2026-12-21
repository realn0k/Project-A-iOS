import Foundation

// Связь с Project A на компьютере: маленький HTTP-сервер, порт 47800.
// Работает в одной Wi-Fi сети и через режим модема iPhone (USB / Bluetooth / Wi-Fi).

struct PCInfo: Equatable {
    var host: String
    var name: String
    var app: String
    var changed: String
    var push: String
    var update: String
    var build: Int
    var stamp: String = ""
    var auto: Bool = true
}

struct UpdateInfo: Equatable {
    var version: String
    var build: Int
    var size: Int
    var source: String     // "pc" или "github"
    var url: String
}

enum PCClient {
    static let port = 47800

    static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 30
        c.timeoutIntervalForResource = 600
        c.waitsForConnectivity = false
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.httpMaximumConnectionsPerHost = 2
        return URLSession(configuration: c)
    }()

    static let probeSession: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 1.5
        c.timeoutIntervalForResource = 2.5
        c.waitsForConnectivity = false
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.httpMaximumConnectionsPerHost = 1
        return URLSession(configuration: c)
    }()

    static func url(_ host: String, _ path: String) -> URL? {
        URL(string: "http://\(host):\(port)\(path)")
    }

    // MARK: поиск компьютера

    static func hello(host: String, timeout: TimeInterval) async -> PCInfo? {
        guard let u = url(host, "/pa/hello") else { return nil }
        var req = URLRequest(url: u, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        req.httpMethod = "GET"
        do {
            let (data, resp) = try await probeSession.data(for: req)
            guard let http = resp as? HTTPURLResponse, http.statusCode == 200,
                  let text = String(data: data, encoding: .utf8), text.hasPrefix("PROJECTA") else { return nil }
            let kv = keyValues(text)
            return PCInfo(host: host,
                          name: kv["name"] ?? host,
                          app: kv["app"] ?? "",
                          changed: kv["changed"] ?? "",
                          push: kv["push"] ?? "0",
                          update: kv["update"] ?? "",
                          build: Int(kv["build"] ?? "") ?? 0,
                          stamp: kv["stamp"] ?? "",
                          auto: (kv["auto"] ?? "1") != "0")
        } catch {
            return nil
        }
    }

    static func keyValues(_ text: String) -> [String: String] {
        var kv: [String: String] = [:]
        for line in text.components(separatedBy: "\n") {
            guard let eq = line.firstIndex(of: "=") else { continue }
            kv[String(line[..<eq])] = String(line[line.index(after: eq)...]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return kv
    }

    // перебор адресов в своих сетях (Wi-Fi и режим модема)
    static func scan() async -> [PCInfo] {
        let hosts = candidateHosts()
        var found: [PCInfo] = []
        var start = 0
        while start < hosts.count {
            let batch = Array(hosts[start..<min(start + 48, hosts.count)])
            let results = await withTaskGroup(of: PCInfo?.self, returning: [PCInfo].self) { group in
                for h in batch {
                    group.addTask { await PCClient.hello(host: h, timeout: 1.2) }
                }
                var out: [PCInfo] = []
                for await r in group {
                    if let r = r { out.append(r) }
                }
                return out
            }
            found.append(contentsOf: results)
            start += 48
        }
        return found
    }

    static func candidateHosts() -> [String] {
        var hosts: [String] = []
        for iface in NetInfo.localIPv4() {
            let n = iface.name
            guard n.hasPrefix("en") || n.hasPrefix("bridge") || n.hasPrefix("ap") else { continue }
            var net = iface.ip & iface.mask
            var size = ~iface.mask
            if size > 255 {
                net = iface.ip & 0xFFFF_FF00
                size = 255
            }
            if size < 2 { continue }
            for i in UInt32(1)..<size {
                let h = net &+ i
                if h != iface.ip {
                    let s = NetInfo.ipString(h)
                    if !hosts.contains(s) { hosts.append(s) }
                }
            }
        }
        return hosts
    }

    // MARK: данные

    static func request(_ host: String, _ path: String, code: String, method: String = "GET",
                        body: Data? = nil, timeout: TimeInterval = 60,
                        contentType: String = "text/plain; charset=utf-8") async throws -> Data {
        guard let u = url(host, path) else { throw SyncError.message(tr("Неверный адрес компьютера", "Computer address incorrect")) }
        var req = URLRequest(url: u, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        req.httpMethod = method
        req.setValue(code, forHTTPHeaderField: "X-ProjectA-Code")
        req.setValue("iPhone", forHTTPHeaderField: "X-ProjectA-Device")
        if let body = body {
            req.httpBody = body
            req.setValue(contentType, forHTTPHeaderField: "Content-Type")
        }
        let result: (Data, URLResponse)
        do {
            result = try await session.data(for: req)
        } catch {
            throw SyncError.message(tr("Компьютер не отвечает. Проверь, что Project A открыт и вы в одной сети.", "The computer isn't answering, so check that \\\\A is open and you're on the same network."))
        }
        let data = result.0
        let resp = result.1
        guard let http = resp as? HTTPURLResponse else { throw SyncError.message(tr("Странный ответ компьютера", "The strange answer is computer")) }
        if http.statusCode == 401 {
            throw SyncError.message(tr("Неверный код. Код на компьютере: Настройки → iPhone.", "The code is wrong. The computer code: The settings \\iPhone."))
        }
        if http.statusCode != 200 {
            let text = String(data: data, encoding: .utf8) ?? ""
            throw SyncError.message(text.isEmpty ? tr("Ошибка \(http.statusCode)","Error \(http.statusCode)") : text)
        }
        return data
    }

    static func pull(host: String, code: String) async throws -> String {
        let data = try await request(host, "/pa/data", code: code)
        guard let text = String(data: data, encoding: .utf8) else { throw SyncError.message(tr("Не удалось прочитать данные", "Could not read data")) }
        return text
    }

    // ответ компьютера: «OK» и отметка его данных после изменения (stamp=…)
    @discardableResult
    static func push(host: String, code: String, bundle: String) async throws -> String {
        let data = try await request(host, "/pa/data", code: code, method: "POST", body: Data(bundle.utf8), timeout: 120)
        return String(data: data, encoding: .utf8) ?? ""
    }

    // своя иконка → компьютер кладёт её в папку проекта iPhone (CustomIcons) для следующей сборки
    static func sendIcon(host: String, code: String, png: Data) async throws -> String {
        let data = try await request(host, "/pa/icon", code: code, method: "POST", body: png, timeout: 60, contentType: "image/png")
        return String(data: data, encoding: .utf8) ?? tr("Готово", "Done")
    }

    // MARK: обновления

    static func updateFromPC(host: String, code: String) async throws -> UpdateInfo? {
        guard let u = url(host, "/pa/update") else { return nil }
        var req = URLRequest(url: u, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        req.setValue(code, forHTTPHeaderField: "X-ProjectA-Code")
        let (data, resp) = try await session.data(for: req)
        guard let http = resp as? HTTPURLResponse else { return nil }
        if http.statusCode == 404 { return nil }
        if http.statusCode == 401 { throw SyncError.message(tr("Неверный код синхронизации", "Wrong sync code")) }
        guard http.statusCode == 200, let text = String(data: data, encoding: .utf8) else { return nil }
        let kv = keyValues(text)
        guard let v = kv["version"], !v.isEmpty else { return nil }
        return UpdateInfo(version: v, build: Int(kv["build"] ?? "") ?? 0, size: Int(kv["size"] ?? "") ?? 0,
                          source: "pc", url: "http://\(host):\(port)/pa/update.ipa")
    }

    private struct GHRelease: Decodable {
        let tag_name: String
        let assets: [GHAsset]
    }

    private struct GHAsset: Decodable {
        let name: String
        let browser_download_url: String
        let size: Int
    }

    // repo: «владелец/репозиторий» на GitHub (публичный)
    static func updateFromGitHub(repo: String) async throws -> UpdateInfo? {
        let clean = repo.trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: "https://github.com/", with: "")
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard clean.contains("/"), let u = URL(string: "https://api.github.com/repos/\(clean)/releases/latest") else {
            throw SyncError.message(tr("Укажи репозиторий в виде «имя/репозиторий»", "Give the \"name/repository\" repository"))
        }
        var req = URLRequest(url: u, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, resp) = try await session.data(for: req)
        guard let http = resp as? HTTPURLResponse else { return nil }
        if http.statusCode == 404 { throw SyncError.message(tr("На GitHub пока нет сборок (или репозиторий закрытый)", "No builds found on GitHub, or the repository is private")) }
        guard http.statusCode == 200 else { throw SyncError.message(tr("GitHub ответил \(http.statusCode)","GitHub returned \(http.statusCode)")) }
        let rel = try JSONDecoder().decode(GHRelease.self, from: data)
        guard let asset = rel.assets.first(where: { $0.name.lowercased().hasSuffix(".ipa") }) else { return nil }
        let parsed = parseTag(rel.tag_name)
        return UpdateInfo(version: parsed.version, build: parsed.build, size: asset.size, source: "github", url: asset.browser_download_url)
    }

    // «v0.2-b7» → 0.2, 7
    static func parseTag(_ tag: String) -> (version: String, build: Int) {
        var t = tag
        if t.hasPrefix("v") || t.hasPrefix("V") { t.removeFirst() }
        let parts = t.components(separatedBy: "-b")
        let version = parts.first ?? t
        let build = parts.count > 1 ? (Int(parts[1]) ?? 0) : 0
        return (version, build)
    }

    // скачать .ipa в «Файлы» → Project A → Обновления
    static func download(_ info: UpdateInfo, code: String) async throws -> URL {
        guard let u = URL(string: info.url) else { throw SyncError.message(tr("Неверная ссылка", "Wrong link")) }
        var req = URLRequest(url: u, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 120)
        if info.source == "pc" { req.setValue(code, forHTTPHeaderField: "X-ProjectA-Code") }
        let (tmp, resp) = try await session.download(for: req)
        guard let http = resp as? HTTPURLResponse, http.statusCode == 200 else {
            throw SyncError.message(tr("Не удалось скачать обновление", "Unable to download update"))
        }
        let dir = updatesDir()
        let dest = dir.appendingPathComponent("ProjectA-\(info.version)" + (info.build > 0 ? "-b\(info.build)" : "") + ".ipa")
        try? FileManager.default.removeItem(at: dest)
        try FileManager.default.moveItem(at: tmp, to: dest)
        return dest
    }

    static func updatesDir() -> URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent(tr("Обновления", "Updates"), isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    // .ipa, которые лежат в «Файлах» приложения (скачанные или скопированные через iTunes)
    static func localIPAs() -> [URL] {
        let fm = FileManager.default
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
        var list: [URL] = []
        for dir in [docs, updatesDir()] {
            let items = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
            for u in items where u.pathExtension.lowercased() == "ipa" { list.append(u) }
        }
        return list.sorted { $0.lastPathComponent > $1.lastPathComponent }
    }
}

// MARK: - Адреса iPhone в локальных сетях

enum NetInfo {
    struct Iface {
        var name: String
        var ip: UInt32
        var mask: UInt32
    }

    static func localIPv4() -> [Iface] {
        var result: [Iface] = []
        var ifaddr: UnsafeMutablePointer<ifaddrs>? = nil
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return [] }
        defer { freeifaddrs(ifaddr) }
        var ptr: UnsafeMutablePointer<ifaddrs>? = first
        while let p = ptr {
            let flags = Int32(bitPattern: p.pointee.ifa_flags)
            let up = (flags & IFF_UP) != 0 && (flags & IFF_RUNNING) != 0 && (flags & IFF_LOOPBACK) == 0
            if up, let addr = p.pointee.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET), let maskPtr = p.pointee.ifa_netmask {
                let name = String(cString: p.pointee.ifa_name)
                let ip = addr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { UInt32(bigEndian: $0.pointee.sin_addr.s_addr) }
                let mask = maskPtr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { UInt32(bigEndian: $0.pointee.sin_addr.s_addr) }
                result.append(Iface(name: name, ip: ip, mask: mask))
            }
            ptr = p.pointee.ifa_next
        }
        return result
    }

    static func ipString(_ v: UInt32) -> String {
        "\((v >> 24) & 255).\((v >> 16) & 255).\((v >> 8) & 255).\(v & 255)"
    }
}
