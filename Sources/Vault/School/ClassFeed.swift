import Foundation

/// One upcoming class as the widget sees it (holidays and cancelled classes already left out).
struct FeedClass: Codable, Hashable {
    var code: String
    var name: String
    var room: String
    var start: Date
    var end: Date
}

/// What the widget shows at one moment.
enum ClassMoment: Equatable {
    /// No class in the feed after now (or no timetable yet).
    case none
    /// In class; `next` is the following class if it's later today.
    case ongoing(FeedClass, next: FeedClass?)
    /// Waiting; `since` is when the previous class ended today (or nil), for the countdown ring.
    case upcoming(FeedClass, since: Date?)
}

/// The class list the app hands the lock-screen widget, through the App Group's
/// shared defaults. Only this phone's own timetable; nothing of the partner's.
enum ClassFeed {
    /// Same group as SharedPairKey.accessGroup (the widget doesn't compile the Keychain code).
    static let appGroup = "group.com.batuhxn.watchlink"
    static let widgetKind = "wl.classes"
    private static let key = "wl.widget.classes"
    /// How far ahead the app writes: the widget keeps working this long without the app opening.
    static let horizon: TimeInterval = 28 * 86_400

    private struct Stored: Codable {
        var classes: [FeedClass]
        var hasTimetable: Bool
    }

    /// Returns whether anything changed (so the app reloads the widget only then).
    @discardableResult
    static func write(_ classes: [FeedClass], hasTimetable: Bool) -> Bool {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let defaults = UserDefaults(suiteName: appGroup),
              let data = try? encoder.encode(Stored(classes: classes, hasTimetable: hasTimetable)),
              defaults.data(forKey: key) != data else { return false }
        defaults.set(data, forKey: key)
        return true
    }

    static func read() -> (classes: [FeedClass], hasTimetable: Bool) {
        guard let data = UserDefaults(suiteName: appGroup)?.data(forKey: key),
              let stored = try? JSONDecoder().decode(Stored.self, from: data) else { return ([], false) }
        return (stored.classes.sorted { $0.start < $1.start }, stored.hasTimetable)
    }

    static func moment(at now: Date, in classes: [FeedClass], calendar: Calendar = .current) -> ClassMoment {
        let sorted = classes.sorted { $0.start < $1.start }
        if let current = sorted.last(where: { $0.start <= now && now < $0.end }) {
            let next = sorted.first { $0.start >= current.end && calendar.isDate($0.start, inSameDayAs: current.start) }
            return .ongoing(current, next: next)
        }
        guard let next = sorted.first(where: { $0.start > now }) else { return .none }
        // The ring's starting point only matters when the next class is today.
        let since = calendar.isDate(next.start, inSameDayAs: now)
            ? sorted.last { $0.end <= now && calendar.isDate($0.end, inSameDayAs: now) }?.end
            : nil
        return .upcoming(next, since: since)
    }

    /// When the widget's picture changes: now, every start and end ahead, and midnight
    /// (the day label and the ring's starting point move). Capped to keep the timeline small.
    static func timeline(from now: Date, classes: [FeedClass], calendar: Calendar = .current, limit: Int = 40) -> [Date] {
        var dates: Set<Date> = [now]
        for item in classes {
            if item.start > now { dates.insert(item.start) }
            if item.end > now { dates.insert(item.end) }
        }
        var day = calendar.startOfDay(for: now)
        for _ in 0..<8 {
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
            dates.insert(day)
        }
        return Array(dates.sorted().prefix(limit))
    }

    /// "Bugün", "Yarın" or the weekday ("Çarşamba") for a class that isn't today.
    static func dayLabel(_ date: Date, now: Date, calendar: Calendar = .current) -> String {
        if calendar.isDate(date, inSameDayAs: now) { return "Bugün" }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now), calendar.isDate(date, inSameDayAs: tomorrow) {
            return "Yarın"
        }
        let names = ["Pazar", "Pazartesi", "Salı", "Çarşamba", "Perşembe", "Cuma", "Cumartesi"]
        return names[calendar.component(.weekday, from: date) - 1]
    }

    static func clock(_ date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }
}
