import Foundation

/// Lines `key⇥stamp⇥value`, where the newest stamp wins. This is how `daily.txt` is stored and
/// merged with the computer, so both sides can edit the same day without losing anything.
struct StampedRows: Equatable {
    struct Row: Equatable {
        var stamp: Int64
        var value: String
    }

    private(set) var rows: [String: Row] = [:]

    init() {}
    init(lines: [String]) { merge(lines) }

    subscript(key: String) -> String? { rows[key]?.value }

    static func now() -> Int64 { Int64((Date().timeIntervalSince1970 * 1000).rounded()) }

    /// Writes a value with a stamp that is always newer than the previous one.
    mutating func put(_ key: String, _ value: String, now: Int64 = StampedRows.now()) {
        let old = rows[key]?.stamp ?? 0
        rows[key] = Row(stamp: max(now, old == .max ? old : old + 1), value: value)
    }

    /// Adds lines from another copy. Returns the keys that changed.
    @discardableResult
    mutating func merge(_ lines: [String]) -> Set<String> {
        var changed = Set<String>()
        for line in lines {
            let p = line.components(separatedBy: "\t")
            guard p.count == 3, let stamp = Int64(p[1]) else { continue }
            if let old = rows[p[0]] {
                if old.stamp > stamp { continue }
                if old.stamp == stamp && old.value >= p[2] { continue }
            }
            rows[p[0]] = Row(stamp: stamp, value: p[2])
            changed.insert(p[0])
        }
        return changed
    }

    func lines() -> [String] {
        rows.keys.sorted().map { key in
            let row = rows[key]!
            return "\(key)\t\(row.stamp)\t\(row.value)"
        }
    }
}
