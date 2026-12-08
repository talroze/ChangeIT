import Foundation

/// One shot-timer run: the buzzer (or manual start) is t = 0, `shotTimes` are seconds after it.
/// Shared by the watch app (records) and the iPhone app (displays history).
struct TimerSession: Codable, Identifiable, Equatable {
    let id: UUID
    let date: Date
    /// True if timing started from a detected buzzer, false for a manual start.
    let startedByBuzzer: Bool
    /// Shot timestamps in seconds after the start, ascending.
    let shotTimes: [Double]

    init(id: UUID = UUID(), date: Date = Date(), startedByBuzzer: Bool, shotTimes: [Double]) {
        self.id = id
        self.date = date
        self.startedByBuzzer = startedByBuzzer
        self.shotTimes = shotTimes
    }

    var shotCount: Int { shotTimes.count }

    /// Buzzer → first shot ("draw" time).
    var firstShot: Double? { shotTimes.first }

    /// Buzzer → last shot.
    var total: Double? { shotTimes.last }

    /// Time between consecutive shots; `splits[0]` is shot 1 → shot 2.
    var splits: [Double] {
        zip(shotTimes.dropFirst(), shotTimes).map { $0 - $1 }
    }

    var bestSplit: Double? { splits.min() }

    var averageSplit: Double? {
        splits.isEmpty ? nil : splits.reduce(0, +) / Double(splits.count)
    }
}

/// Keeps the most recent sessions in UserDefaults (newest first).
final class TimerSessionStore {
    static let key = "ammotracker.timerSessions"
    static let maxSessions = 100

    private let defaults: UserDefaults

    init(userDefaults: UserDefaults = .standard) {
        defaults = userDefaults
    }

    func load() -> [TimerSession] {
        guard let data = defaults.data(forKey: Self.key),
              let sessions = try? JSONDecoder().decode([TimerSession].self, from: data) else { return [] }
        return sessions
    }

    /// Inserts (or replaces by id) and returns the updated list.
    @discardableResult
    func add(_ session: TimerSession) -> [TimerSession] {
        var all = load().filter { $0.id != session.id }
        all.insert(session, at: 0)
        all.sort { $0.date > $1.date }
        save(Array(all.prefix(Self.maxSessions)))
        return load()
    }

    @discardableResult
    func delete(id: UUID) -> [TimerSession] {
        save(load().filter { $0.id != id })
        return load()
    }

    private func save(_ sessions: [TimerSession]) {
        guard let data = try? JSONEncoder().encode(sessions) else { return }
        defaults.set(data, forKey: Self.key)
    }
}
