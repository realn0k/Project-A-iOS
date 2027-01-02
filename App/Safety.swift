import MetricKit
import SwiftUI

/// Helps when the app is closed by an error. iOS hands over a report at the next start, and after
/// several broken starts the app opens in a simpler way, so that the data can still be reached.
final class Safety: NSObject, MXMetricManagerSubscriber {
    private static let shared = Safety()
    private static let key = "start.unfinished"

    /// The last starts ended within seconds. This one opens the first tab, without big movements
    /// and without the work that can wait.
    private(set) static var calm = false

    /// The very first thing the app does.
    static func begin() {
        let broken = UserDefaults.standard.integer(forKey: key)
        calm = broken >= 2
        UserDefaults.standard.set(broken + 1, forKey: key)
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { settled() }
        MXMetricManager.shared.add(shared)
    }

    /// The start went well, or the app was closed by its owner.
    static func settled() { UserDefaults.standard.removeObject(forKey: key) }

    // MARK: Reports

    private static var folder: URL { Disk.documents.appendingPathComponent("Crash reports", isDirectory: true) }

    /// The newest report. It holds the place in the code and the model of the iPhone, no data of the owner.
    static var report: URL? {
        let all = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return all.filter { $0.pathExtension == "json" }.max { $0.lastPathComponent < $1.lastPathComponent }
    }

    func didReceive(_ payloads: [MXMetricPayload]) {}

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        let files = FileManager.default
        for p in payloads where !(p.crashDiagnostics ?? []).isEmpty {
            let time = Int(p.timeStampEnd.timeIntervalSince1970)
            try? files.createDirectory(at: Safety.folder, withIntermediateDirectories: true)
            try? p.jsonRepresentation().write(to: Safety.folder.appendingPathComponent("ProjectA-\(AppInfo.version)-b\(AppInfo.build)-\(time).json"), options: .atomic)
        }
        let old = ((try? files.contentsOfDirectory(at: Safety.folder, includingPropertiesForKeys: nil)) ?? []).sorted { $0.lastPathComponent > $1.lastPathComponent }
        for url in old.dropFirst(10) { try? files.removeItem(at: url) }
    }
}
