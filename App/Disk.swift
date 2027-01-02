import Foundation
import UIKit

/// Text files of the app. Same folder and format as version 1, so an update over the old app
/// keeps all data.
final class Disk {
    let root: URL
    let data: URL
    private let queue = DispatchQueue(label: "projecta.disk", qos: .utility)
    /// Files that exist but could not be read. They are never overwritten.
    private(set) var broken: Set<String> = []
    private(set) var writeFailed = false

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        root = base.appendingPathComponent("ProjectA", isDirectory: true)
        data = root.appendingPathComponent("Data", isDirectory: true)
        try? FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
    }

    func url(_ name: String) -> URL { data.appendingPathComponent(name) }
    func exists(_ name: String) -> Bool { FileManager.default.fileExists(atPath: url(name).path) }

    func read(_ name: String) -> [String] {
        queue.sync {}
        guard exists(name) else { broken.remove(name); return [] }
        do {
            let bytes = try Data(contentsOf: url(name))
            broken.remove(name)
            return Lines.split(String(decoding: bytes, as: UTF8.self))
        } catch {
            broken.insert(name)
            return []
        }
    }

    func write(_ name: String, _ lines: [String]) { write(name) { lines } }
    func write(_ name: String, _ rows: StampedRows) { write(name) { rows.lines() } }

    private func write(_ name: String, _ lines: @escaping () -> [String]) {
        guard !broken.contains(name) else { return }
        let target = url(name)
        queue.async { [weak self] in
            do {
                try Data(Lines.join(lines()).utf8).write(to: target, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
                self?.writeFailed = false
            } catch {
                self?.writeFailed = true
            }
        }
    }

    func delete(_ name: String) {
        let target = url(name)
        queue.async { try? FileManager.default.removeItem(at: target) }
    }

    /// Waits until everything is on disk.
    func finish() { queue.sync {} }

    // MARK: Folders

    func folder(_ name: String) -> URL {
        let url = root.appendingPathComponent(name, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// Visible in the Files app and in iTunes.
    static var documents: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0] }

    static var backups: URL {
        let url = documents.appendingPathComponent("Backups", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// Downloaded .ipa files, the same folder as in version 1.
    static var updates: URL {
        let url = documents.appendingPathComponent(L("Обновления", "Updates"), isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}

enum AppInfo {
    static let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.0.0"
    static let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0"
    static var device: String { UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone" }
}
