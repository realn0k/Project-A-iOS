#if DEBUG
import Foundation

/// For tests in a simulator: writes down when the main thread stood still and what it was doing.
/// A simulator shares /tmp with the Mac, so tools/screens.sh can print the file. Not part of
/// release builds.
enum Trace {
    static let path = "/tmp/projecta-trace.txt"
    private static var file: Int32 = -1
    private static let frames = UnsafeMutablePointer<UnsafeMutableRawPointer?>.allocate(capacity: 96)

    /// Called on the main thread.
    static func start() {
        guard file < 0 else { return }
        file = open(path, O_WRONLY | O_CREAT | O_APPEND, 0o644)
        guard file >= 0 else { return }
        // Made now: nothing may be allocated inside the signal.
        frames.initialize(repeating: nil, count: 96)
        signal(SIGUSR1) { _ in
            let count = backtrace(Trace.frames, 96)
            backtrace_symbols_fd(Trace.frames, count, Trace.file)
        }
        let main = pthread_self()
        note("start")
        Thread.detachNewThread {
            while true {
                let sent = Date(), answer = DispatchSemaphore(value: 0)
                DispatchQueue.main.async { answer.signal() }
                if answer.wait(timeout: .now() + 0.25) == .timedOut {
                    pthread_kill(main, SIGUSR1)
                    answer.wait()
                    note(String(format: "stall %.2f", Date().timeIntervalSince(sent)), at: sent)
                }
                usleep(25_000)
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
