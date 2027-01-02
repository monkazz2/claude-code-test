import Foundation

/// Every number on the Stats tab, worked out from the ratings.
struct YearStats {
    struct Bucket: Identifiable, Equatable {
        let id: Int
        let average: Double?
        let count: Int
    }

    struct Run: Equatable {
        let start: DayID
        let length: Int
        var end: DayID { start.advanced(by: length - 1) ?? start }
    }

    struct TrendPoint: Identifiable, Equatable {
        let day: DayID
        let value: Double
        /// Changes after a gap, so the chart doesn't draw a line across missing weeks.
        let segment: Int
        var id: Int { day.ordinal }
    }

    struct Swing: Equatable {
        let day: DayID
        let change: Int
    }

    struct TagImpact: Identifiable, Equatable {
        let tag: String
        let average: Double
        let count: Int
        /// Average on days with the tag minus the average on days without it.
        let difference: Double
        var id: String { tag }
    }

    struct Window: Equatable {
        let start: DayID
        let average: Double
    }

    static let goodThreshold = 7
    static let lowThreshold = 4
    static let minimumTagDays = 3

    /// Rated days in date order.
    let days: [(day: DayID, entry: Entry)]
    let elapsedDays: Int
    private let ratings: [DayID: Int]

    init(entries: [DayID: Entry], elapsedDays: Int) {
        let rated = entries.filter { $0.key.ordinal <= elapsedDays }
        days = rated.sorted { $0.key < $1.key }.map { (day: $0.key, entry: $0.value) }
        ratings = rated.mapValues(\.rating)
        self.elapsedDays = elapsedDays
    }

    // MARK: Overview

    var count: Int { days.count }
    var isEmpty: Bool { days.isEmpty }
    var average: Double? { Self.mean(days.map(\.entry.rating)) }
    var completion: Double { elapsedDays == 0 ? 0 : Double(count) / Double(elapsedDays) }

    var median: Double? {
        guard !days.isEmpty else { return nil }
        let sorted = days.map(\.entry.rating).sorted()
        let middle = sorted.count / 2
        return sorted.count % 2 == 1 ? Double(sorted[middle]) : Double(sorted[middle - 1] + sorted[middle]) / 2
    }

    /// Typical distance from the average (population standard deviation).
    var spread: Double? {
        guard count > 1, let average else { return nil }
        let squares = days.map { pow(Double($0.entry.rating) - average, 2) }
        return (squares.reduce(0, +) / Double(count)).squareRoot()
    }

    /// How often each rating was given; index 0 is a rating of 1.
    var distribution: [Int] {
        var result = Array(repeating: 0, count: 10)
        for item in days { result[item.entry.rating - 1] += 1 }
        return result
    }

    var goodShare: Double { share { $0 >= Self.goodThreshold } }
    var lowShare: Double { share { $0 <= Self.lowThreshold } }

    // MARK: Averages by period

    var byMonth: [Bucket] { buckets(1...12) { $0.month } }
    var byWeekday: [Bucket] { buckets(1...7) { $0.weekday } }
    var weekend: Double? { Self.mean(days.filter { $0.day.isWeekend }.map(\.entry.rating)) }
    var weekdays: Double? { Self.mean(days.filter { !$0.day.isWeekend }.map(\.entry.rating)) }

    /// Last 30 days minus the 30 before them. Needs 7 ratings in each.
    var recentChange: Double? {
        let split = elapsedDays - 30
        let recent = days.filter { $0.day.ordinal > split }.map(\.entry.rating)
        let earlier = days.filter { $0.day.ordinal <= split && $0.day.ordinal > split - 30 }.map(\.entry.rating)
        guard recent.count >= 7, earlier.count >= 7, let a = Self.mean(recent), let b = Self.mean(earlier) else { return nil }
        return a - b
    }

    // MARK: Trend

    /// Average of each day and the six before it, where at least 3 of those 7 are rated.
    var trend: [TrendPoint] {
        var points: [TrendPoint] = []
        var segment = 0
        for day in DayID.all.prefix(elapsedDays) {
            guard let value = windowAverage(endingAt: day, minimum: 3) else { continue }
            if let last = points.last, last.day.ordinal != day.ordinal - 1 { segment += 1 }
            points.append(TrendPoint(day: day, value: value, segment: segment))
        }
        return points
    }

    /// Best 7 days in a row, with at least 5 of them rated.
    var bestWeek: Window? { weeks.max { $0.average < $1.average } }
    var worstWeek: Window? { weeks.min { $0.average < $1.average } }

    private var weeks: [Window] {
        DayID.all.prefix(elapsedDays).dropFirst(6).compactMap { end in
            guard let average = windowAverage(endingAt: end, minimum: 5), let start = end.advanced(by: -6) else { return nil }
            return Window(start: start, average: average)
        }
    }

    // MARK: Streaks

    /// Days rated in a row up to today. An unrated today doesn't break it yet.
    var currentStreak: Int {
        guard elapsedDays > 0 else { return 0 }
        var ordinal = elapsedDays
        if rating(at: ordinal) == nil { ordinal -= 1 }
        var length = 0
        while rating(at: ordinal) != nil {
            length += 1
            ordinal -= 1
        }
        return length
    }

    var longestStreak: Run? { longestRun { _ in true } }
    var longestGoodRun: Run? { longestRun { $0 >= Self.goodThreshold } }
    var longestLowRun: Run? { longestRun { $0 <= Self.lowThreshold } }

    // MARK: Highlights

    /// Ties go to the most recent day.
    func bestDays(_ limit: Int) -> [(day: DayID, entry: Entry)] {
        Array(days.sorted { ($0.entry.rating, $0.day.ordinal) > ($1.entry.rating, $1.day.ordinal) }.prefix(limit))
    }

    func worstDays(_ limit: Int) -> [(day: DayID, entry: Entry)] {
        Array(days.sorted { (-$0.entry.rating, $0.day.ordinal) > (-$1.entry.rating, $1.day.ordinal) }.prefix(limit))
    }

    var biggestRise: Swing? { swings.filter { $0.change > 0 }.max { $0.change < $1.change } }
    var biggestDrop: Swing? { swings.filter { $0.change < 0 }.min { $0.change < $1.change } }

    private var swings: [Swing] {
        days.compactMap { item in
            rating(at: item.day.ordinal - 1).map { Swing(day: item.day, change: item.entry.rating - $0) }
        }
    }

    // MARK: Tags

    /// Tags used on at least 3 days (with at least 3 days without), best first.
    var tagImpacts: [TagImpact] {
        Set(days.flatMap(\.entry.tags)).compactMap { tag in
            let with = days.filter { $0.entry.tags.contains(tag) }.map(\.entry.rating)
            let without = days.filter { !$0.entry.tags.contains(tag) }.map(\.entry.rating)
            guard with.count >= Self.minimumTagDays, without.count >= Self.minimumTagDays,
                  let a = Self.mean(with), let b = Self.mean(without) else { return nil }
            return TagImpact(tag: tag, average: a, count: with.count, difference: a - b)
        }
        .sorted { ($0.difference, $1.tag) > ($1.difference, $0.tag) }
    }

    // MARK: Helpers

    private func rating(at ordinal: Int) -> Int? { DayID(ordinal: ordinal).flatMap { ratings[$0] } }

    private func share(where matches: (Int) -> Bool) -> Double {
        isEmpty ? 0 : Double(days.filter { matches($0.entry.rating) }.count) / Double(count)
    }

    private func buckets(_ range: ClosedRange<Int>, key: (DayID) -> Int) -> [Bucket] {
        let groups = Dictionary(grouping: days) { key($0.day) }
        return range.map { id in
            let values = groups[id, default: []].map(\.entry.rating)
            return Bucket(id: id, average: Self.mean(values), count: values.count)
        }
    }

    private func windowAverage(endingAt day: DayID, minimum: Int) -> Double? {
        let values = (day.ordinal - 6...day.ordinal).compactMap(rating(at:))
        return values.count >= minimum ? Self.mean(values) : nil
    }

    private func longestRun(where matches: (Int) -> Bool) -> Run? {
        var best: Run?
        var start: DayID?
        var length = 0
        for day in DayID.all.prefix(elapsedDays) {
            guard let rating = ratings[day], matches(rating) else {
                start = nil
                length = 0
                continue
            }
            if start == nil { start = day }
            length += 1
            if let start, length > (best?.length ?? 0) { best = Run(start: start, length: length) }
        }
        return best
    }

    private static func mean(_ values: [Int]) -> Double? {
        values.isEmpty ? nil : Double(values.reduce(0, +)) / Double(values.count)
    }
}
