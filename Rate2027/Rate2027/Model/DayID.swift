import Foundation

/// One of the 365 days of 2027, stored as its position in the year (1...365).
///
/// Using a position instead of a `Date` means a rating can never slide to a
/// neighbouring day when the phone changes time zone.
struct DayID: Hashable, Comparable, Identifiable {
    static let year = 2027
    static let count = 365
    static let monthLengths = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
    static let all: [DayID] = (1...count).map { DayID(unchecked: $0) }

    let ordinal: Int
    var id: Int { ordinal }

    private init(unchecked ordinal: Int) { self.ordinal = ordinal }

    init?(ordinal: Int) {
        guard (1...Self.count).contains(ordinal) else { return nil }
        self.ordinal = ordinal
    }

    init?(month: Int, day: Int) {
        guard (1...12).contains(month), (1...Self.monthLengths[month - 1]).contains(day) else { return nil }
        ordinal = Self.monthLengths.prefix(month - 1).reduce(0, +) + day
    }

    /// Parses `2027-03-09`. Any other year is rejected.
    init?(iso: String) {
        let parts = iso.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0] == "2027", parts[1].count == 2, parts[2].count == 2,
              let month = Int(parts[1]), let day = Int(parts[2]) else { return nil }
        self.init(month: month, day: day)
    }

    /// 1...12
    var month: Int { monthAndDay.month }
    /// 1...31
    var day: Int { monthAndDay.day }

    private var monthAndDay: (month: Int, day: Int) {
        var rest = ordinal
        for (index, length) in Self.monthLengths.enumerated() {
            if rest <= length { return (index + 1, rest) }
            rest -= length
        }
        return (12, 31)
    }

    /// 1 = Sunday ... 7 = Saturday, like `Calendar`. 1 January 2027 is a Friday.
    var weekday: Int { (ordinal - 1 + 5) % 7 + 1 }
    var isWeekend: Bool { weekday == 1 || weekday == 7 }

    var iso: String { "\(Self.year)-\(Self.pad(month))-\(Self.pad(day))" }

    /// Noon local time, for display and notifications.
    var date: Date {
        Self.gregorian().date(from: DateComponents(year: Self.year, month: month, day: day, hour: 12)) ?? .distantPast
    }

    func advanced(by days: Int) -> DayID? { DayID(ordinal: ordinal + days) }

    static func < (lhs: DayID, rhs: DayID) -> Bool { lhs.ordinal < rhs.ordinal }

    static func gregorian(timeZone: TimeZone = .current) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    private static func pad(_ value: Int) -> String { value < 10 ? "0\(value)" : "\(value)" }
}

/// Where "now" sits relative to 2027.
enum YearPhase: Equatable {
    case before(daysUntilStart: Int)
    case during(DayID)
    case after

    init(now: Date, timeZone: TimeZone = .current) {
        let calendar = DayID.gregorian(timeZone: timeZone)
        let parts = calendar.dateComponents([.year, .month, .day], from: now)
        let year = parts.year ?? 0
        if year > DayID.year {
            self = .after
        } else if year == DayID.year, let day = DayID(month: parts.month ?? 0, day: parts.day ?? 0) {
            self = .during(day)
        } else {
            let start = calendar.date(from: DateComponents(year: DayID.year, month: 1, day: 1)) ?? now
            let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: start).day ?? 0
            self = .before(daysUntilStart: days)
        }
    }

    var today: DayID? {
        if case .during(let day) = self { return day }
        return nil
    }

    /// How many days can be rated so far. Future days stay locked.
    var elapsedDays: Int {
        switch self {
        case .before: return 0
        case .during(let day): return day.ordinal
        case .after: return DayID.count
        }
    }
}
