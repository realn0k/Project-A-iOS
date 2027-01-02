#if DEBUG
import Foundation

/// For tests in a simulator: writes down when the main thread stood still and what it was doing.
/// A simulator shares /tmp with the Mac, so tools/screens.sh can print the file. Not part of
/// release builds.
enum Trace {
    static let path = "/tmp/projecta-trace.txt"
    private static var file: Int32 = -1
    private static let depth = 700
    private static let frames = UnsafeMutablePointer<UnsafeMutableRawPointer?>.allocate(capacity: depth)

    /// Called on the main thread.
    static func start() {
        guard file < 0 else { return }
        file = open(path, O_WRONLY | O_CREAT | O_APPEND, 0o644)
        guard file >= 0 else { return }
        // Made now: nothing may be allocated inside the signal.
        frames.initialize(repeating: nil, count: depth)
        signal(SIGUSR1) { _ in
            let count = backtrace(Trace.frames, Int32(Trace.depth))
            backtrace_symbols_fd(Trace.frames, count, Trace.file)
        }
        let main = pthread_self()
        note("start")
        watchStack()
        Thread.detachNewThread {
            while true {
                let sent = Date(), answer = DispatchSemaphore(value: 0)
                DispatchQueue.main.async { answer.signal() }
                if answer.wait(timeout: .now() + 0.25) == .timedOut {
                    // Looks several times: one look says little about a long stop.
                    repeat { pthread_kill(main, SIGUSR1) } while answer.wait(timeout: .now() + 0.4) == .timedOut
                    note(String(format: "stall %.2f", Date().timeIntervalSince(sent)), at: sent)
                }
                usleep(25_000)
            }
        }
    }

    /// A simulator gives the main thread 8 MB of stack, an iPhone only 1 MB, so an app that needs more
    /// fails on the iPhone alone. The free part is filled with a pattern here; the deepest place where
    /// it is gone tells how much was used.
    private static func watchStack() {
        let me = pthread_self()
        let top = UInt(bitPattern: pthread_get_stackaddr_np(me)), size = UInt(pthread_get_stacksize_np(me))
        var local: UInt = 0
        let here = withUnsafeMutablePointer(to: &local) { UInt(bitPattern: $0) }
        let low = (top - min(size, 8 << 20) + 131_072) & ~15, high = (here - 65_536) & ~15
        note("stack size \(size / 1024) KB, used at start \((top - here) / 1024) KB")
        guard low < high, let free = UnsafeMutablePointer<UInt64>(bitPattern: low) else { return }
        let count = Int(high - low) / 8, mark: UInt64 = 0x5A5A_1234_5A5A_4321
        free.update(repeating: mark, count: count)
        Thread.detachNewThread {
            var told: UInt = 0
            while true {
                usleep(500_000)
                var i = 0
                while i < count && free[i] == mark { i += 1 }
                let used = top - (low + UInt(i) * 8)
                if used > told + 16_384 {
                    told = used
                    note("stack used \(used / 1024) KB")
                }
            }
        }
    }

    static func note(_ text: String, at time: Date = Date()) {
        guard file >= 0 else { return }
        let line = String(format: "%.3f app %@\n", time.timeIntervalSince1970, text)
        write(file, line, strlen(line))
    }
}
#endif
