import Foundation

/// What happened today. Persisted so a relaunch keeps the day's numbers.
struct DayStats: Codable, Equatable {
    var day: String
    var focusSeconds: TimeInterval = 0
    var sessions = 0
    var breaksTaken = 0
    var breaksSkipped = 0
    var snoozes = 0
    var longestStretch: TimeInterval = 0

    static let storageKey = "respite.today"

    static func key(for date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func load(from defaults: UserDefaults, now: Date) -> DayStats {
        let today = key(for: now)
        if let data = defaults.data(forKey: storageKey),
           let stats = try? JSONDecoder().decode(DayStats.self, from: data),
           stats.day == today {
            return stats
        }
        return DayStats(day: today)
    }

    func save(to defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(self) {
            defaults.set(data, forKey: Self.storageKey)
        }
    }

    /// 0–100. Our own simple measure: rewards taking breaks and keeping stretches near the plan.
    func score(targetStretch: TimeInterval) -> Int {
        let total = breaksTaken + breaksSkipped
        let adherence = total == 0 ? 1.0 : Double(breaksTaken) / Double(total)
        let overrun = longestStretch <= targetStretch * 1.2 ? 1.0 : max(0, 1 - (longestStretch - targetStretch * 1.2) / (targetStretch * 2))
        return Int((overrun * 60 + adherence * 40).rounded())
    }
}
