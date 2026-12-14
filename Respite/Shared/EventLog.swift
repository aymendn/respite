import Foundation

/// Append-only log of what Respite did, one JSON object per line (idea from TomatoBar).
/// Lives in ~/Library/Logs/Respite/events.log, so Console.app shows it too.
/// Useful for debugging ("why did that break start?") and for your own stats.
final class EventLog {
    static let shared = EventLog()

    let url: URL
    private let handle: FileHandle?
    private let encoder: JSONEncoder
    private static let maxBytes: UInt64 = 5 * 1024 * 1024

    struct Entry: Encodable {
        let time: Date
        let event: String
        var detail: [String: String] = [:]
    }

    init(directory: URL? = nil) {
        let dir = directory ?? FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Logs/Respite", isDirectory: true)
        url = dir.appendingPathComponent("events.log")
        encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        encoder.dateEncodingStrategy = .iso8601

        let fm = FileManager.default
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        // Keep it bounded: start over (keeping one previous file) past 5 MB.
        if let size = (try? fm.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.uint64Value, size > Self.maxBytes {
            let old = dir.appendingPathComponent("events.previous.log")
            try? fm.removeItem(at: old)
            try? fm.moveItem(at: url, to: old)
        }
        if !fm.fileExists(atPath: url.path) {
            fm.createFile(atPath: url.path, contents: nil)
        }
        handle = try? FileHandle(forWritingTo: url)
        _ = try? handle?.seekToEnd()
    }

    func append(_ event: String, _ detail: [String: String] = [:]) {
        guard let handle, let data = try? encoder.encode(Entry(time: Date(), event: event, detail: detail)) else { return }
        do {
            try handle.write(contentsOf: data + Data([0x0A]))
        } catch {
            NSLog("Respite: cannot write event log: \(error.localizedDescription)")
        }
    }

    func append(_ event: EngineEvent) {
        switch event {
        case .headsUp: append("heads-up")
        case .countdown: append("countdown")
        case .postponed: append("postponed")
        case .paused: append("paused")
        case .resumed: append("resumed")
        case .naturalBreak: append("natural-break")
        case .breakStarted(let s):
            append("break-started", ["kind": s.kind.rawValue, "seconds": String(Int(s.duration))])
        case .breakEnded(let s, let completed):
            append("break-ended", ["kind": s.kind.rawValue, "completed": String(completed),
                                   "elapsed": String(Int(s.elapsed.rounded()))])
        case .wellness(let kind):
            append("wellness", ["kind": kind.rawValue])
        }
    }
}
