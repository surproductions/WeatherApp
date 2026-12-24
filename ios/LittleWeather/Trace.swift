import Foundation

/// Launch timings, written to Documents/trace.txt in debug builds and read by the CI job.
enum Trace {
    #if DEBUG
    private static let queue = DispatchQueue(label: "trace")
    nonisolated(unsafe) private static var began = Date.now
    nonisolated(unsafe) private static var beat = Date.now
    nonisolated(unsafe) private static var timer: Timer?
    private static let file = URL.documentsDirectory.appending(path: "trace.txt")

    /// Starts the clock, and notes whenever the main thread is held up for more than a second.
    static func start() {
        began = .now
        beat = .now
        try? Data().write(to: file)
        mark("start")
        timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { _ in
            let gap = Date.now.timeIntervalSince(beat)
            if gap > 1 { mark(String(format: "main thread was held up for %.1fs", gap)) }
            beat = .now
        }
    }

    static func mark(_ what: String) {
        let line = String(format: "%6.2f  %@\n", Date.now.timeIntervalSince(began), what)
        queue.async {
            guard let h = try? FileHandle(forWritingTo: file) else { return }
            _ = try? h.seekToEnd()
            try? h.write(contentsOf: Data(line.utf8))
            try? h.close()
        }
    }
    #else
    static func start() {}
    static func mark(_ what: String) {}
    #endif
}
