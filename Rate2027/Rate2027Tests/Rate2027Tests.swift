import XCTest
@testable import Rate2027

final class DayIDTests: XCTestCase {
    func testMatchesTheRealCalendar() {
        let calendar = DayID.gregorian()
        XCTAssertEqual(DayID.all.count, 365)
        for day in DayID.all {
            let parts = calendar.dateComponents([.year, .month, .day, .weekday], from: day.date)
            XCTAssertEqual(parts.year, 2027)
            XCTAssertEqual(parts.month, day.month)
            XCTAssertEqual(parts.day, day.day)
            XCTAssertEqual(parts.weekday, day.weekday)
            XCTAssertEqual(DayID(iso: day.iso), day)
        }
    }

    func testRejectsDaysOutside2027() {
        for iso in ["2026-12-31", "2027-02-29", "2027-13-01", "2027-00-10", "2027-1-1", "hello", ""] {
            XCTAssertNil(DayID(iso: iso), iso)
        }
        XCTAssertNil(DayID(ordinal: 0))
        XCTAssertNil(DayID(ordinal: 366))
    }

    func testPhaseUsesLocalTime() throws {
        let midnightUTC = try XCTUnwrap(ISO8601DateFormatter().date(from: "2027-01-01T00:30:00Z"))
        let newYork = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let berlin = try XCTUnwrap(TimeZone(identifier: "Europe/Berlin"))
        XCTAssertEqual(YearPhase(now: midnightUTC, timeZone: newYork), .before(daysUntilStart: 1))
        XCTAssertEqual(YearPhase(now: midnightUTC, timeZone: berlin).today?.iso, "2027-01-01")
        let after = try XCTUnwrap(ISO8601DateFormatter().date(from: "2028-01-02T00:00:00Z"))
        XCTAssertEqual(YearPhase(now: after, timeZone: berlin), .after)
        XCTAssertEqual(YearPhase.after.elapsedDays, 365)
    }
}

final class YearStatsTests: XCTestCase {
    /// Ratings from 1 January on; nil is an unrated day.
    private func stats(_ ratings: [Int?], tags: [Int: [String]] = [:], elapsed: Int? = nil) -> YearStats {
        var entries: [DayID: Entry] = [:]
        for (index, rating) in ratings.enumerated() {
            if let rating { entries[DayID.all[index]] = Entry(rating: rating, tags: tags[index + 1] ?? []) }
        }
        return YearStats(entries: entries, elapsedDays: elapsed ?? ratings.count)
    }

    func testEmptyYear() {
        for elapsed in [0, 1, 365] {
            let empty = stats([], elapsed: elapsed)
            XCTAssertTrue(empty.isEmpty)
            XCTAssertNil(empty.average)
            XCTAssertNil(empty.median)
            XCTAssertNil(empty.bestWeek)
            XCTAssertNil(empty.longestStreak)
            XCTAssertEqual(empty.completion, 0)
            XCTAssertEqual(empty.currentStreak, 0)
            XCTAssertTrue(empty.trend.isEmpty)
            XCTAssertTrue(empty.tagImpacts.isEmpty)
        }
    }

    func testOverview() throws {
        let s = stats([2, 4, nil, 10, 8])
        XCTAssertEqual(s.count, 4)
        XCTAssertEqual(s.average, 6)
        XCTAssertEqual(s.median, 6)
        XCTAssertEqual(s.completion, 0.8, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(s.spread), 10.0.squareRoot(), accuracy: 1e-9)
        XCTAssertEqual(s.distribution, [0, 1, 0, 1, 0, 0, 0, 1, 0, 1])
        XCTAssertEqual(s.goodShare, 0.5)
        XCTAssertEqual(s.lowShare, 0.5)
    }

    func testCurrentStreakSurvivesAnUnratedToday() {
        XCTAssertEqual(stats([5, nil, 5, 5, 5]).currentStreak, 3)
        XCTAssertEqual(stats([5, nil, 5, 5, nil]).currentStreak, 2)
        XCTAssertEqual(stats([5, 5, 5, nil, nil]).currentStreak, 0)
    }

    func testRuns() {
        let s = stats([7, 8, nil, 9, 7, 10, 3, 4, 6])
        XCTAssertEqual(s.longestStreak, .init(start: DayID.all[3], length: 6))
        XCTAssertEqual(s.longestGoodRun, .init(start: DayID.all[3], length: 3))
        XCTAssertEqual(s.longestLowRun, .init(start: DayID.all[6], length: 2))
        XCTAssertEqual(s.longestGoodRun?.end, DayID.all[5])
    }

    func testSwingsOnlyCompareNeighbouringDays() {
        let s = stats([1, nil, 10, 4, 6])
        XCTAssertEqual(s.biggestRise, .init(day: DayID.all[4], change: 2))
        XCTAssertEqual(s.biggestDrop, .init(day: DayID.all[3], change: -6))
    }

    func testPeriods() {
        // 1 January 2027 is a Friday.
        let s = stats([4, 8, 10, 6])
        XCTAssertEqual(s.weekend, 9)
        XCTAssertEqual(s.weekdays, 5)
        XCTAssertEqual(s.byWeekday[5], .init(id: 6, average: 4, count: 1))
        XCTAssertEqual(s.byMonth[0], .init(id: 1, average: 7, count: 4))
        XCTAssertEqual(s.byMonth[1], .init(id: 2, average: nil, count: 0))
    }

    func testTrendBreaksAtGaps() {
        let s = stats([6, 6, 9] + Array(repeating: nil, count: 10) + [3, 3, 3])
        XCTAssertEqual(s.trend.first, .init(day: DayID.all[2], value: 7, segment: 0))
        XCTAssertEqual(s.trend.last, .init(day: DayID.all[15], value: 3, segment: 1))
    }

    func testBestAndWorstWeek() {
        let s = stats(Array(repeating: 3, count: 7) + Array(repeating: 9, count: 7))
        XCTAssertEqual(s.bestWeek, .init(start: DayID.all[7], average: 9))
        XCTAssertEqual(s.worstWeek, .init(start: DayID.all[0], average: 3))
    }

    func testRecentChange() {
        XCTAssertEqual(stats(Array(repeating: 5, count: 30) + Array(repeating: 7, count: 30)).recentChange, 2)
        XCTAssertNil(stats(Array(repeating: 5, count: 30)).recentChange)
    }

    func testTagImpact() {
        let s = stats([9, 9, 9, 5, 5, 5], tags: [1: ["Friends"], 2: ["Friends"], 3: ["Friends", "Rare"]])
        XCTAssertEqual(s.tagImpacts, [.init(tag: "Friends", average: 9, count: 3, difference: 4)])
    }

    func testBestDaysPreferRecentOnTies() {
        let s = stats([9, 2, 9, 2])
        XCTAssertEqual(s.bestDays(2).map(\.day.ordinal), [3, 1])
        XCTAssertEqual(s.worstDays(2).map(\.day.ordinal), [4, 2])
    }
}

@MainActor
final class JournalStoreTests: XCTestCase {
    private func temporaryFile() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString)/journal.json")
    }

    private func store(_ url: URL?, today: Int = 10) -> JournalStore {
        JournalStore(fileURL: url, now: { DayID.all[today - 1].date })
    }

    func testSavesAndReloads() async throws {
        let url = temporaryFile()
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let first = store(url)
        let day = DayID.all[4]
        first.rate(day, 8)
        first.setNote("Snow, \"finally\"\nand cocoa ❄️", for: day)
        first.toggleTag("Friends", for: day)
        XCTAssertEqual(first.addTag("  Chess "), "Chess")
        first.flush()

        let second = store(url)
        XCTAssertNil(second.problem)
        XCTAssertEqual(second.journal, first.journal)
        XCTAssertEqual(second.entry(for: day)?.tags, ["Friends"])
    }

    func testFutureDaysAreLocked() async {
        let s = store(nil)
        s.rate(DayID.all[10], 8)
        s.rate(DayID.all[9], 11)
        XCTAssertTrue(s.journal.entries.isEmpty)
        s.rate(DayID.all[9], 8)
        XCTAssertEqual(s.stats.count, 1)
        XCTAssertEqual(s.missedDays.map(\.ordinal), Array((1...9).reversed()))
    }

    func testChangingARatingKeepsTheNote() async {
        let s = store(nil)
        let day = DayID.all[0]
        s.setNote("ignored until rated", for: day)
        XCTAssertNil(s.entry(for: day))
        s.rate(day, 3)
        s.setNote("kept", for: day)
        s.rate(day, 9)
        XCTAssertEqual(s.entry(for: day), Entry(rating: 9, note: "kept"))
    }

    func testDamagedFileIsSetAside() async throws {
        let url = temporaryFile()
        let folder = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("{oops".utf8).write(to: url)
        let s = store(url)
        XCTAssertNotNil(s.problem)
        XCTAssertTrue(s.isLoaded)
        let files = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        XCTAssertEqual(files.count, 1)
        XCTAssertTrue(files[0].hasPrefix("journal-damaged-"))
    }
}

final class JournalTests: XCTestCase {
    func testBackupRejectsInvalidRatings() {
        let bad = #"{"version":1,"tags":[],"entries":{"2027-01-01":{"rating":42,"note":"","tags":[]}}}"#
        XCTAssertThrowsError(try Journal(data: Data(bad.utf8)))
        let wrongYear = bad.replacingOccurrences(of: "2027", with: "2026").replacingOccurrences(of: "42", with: "4")
        XCTAssertThrowsError(try Journal(data: Data(wrongYear.utf8)))
    }

    func testRemovingATagRemovesItFromDays() {
        var journal = Journal()
        journal.entries[DayID.all[0]] = Entry(rating: 5, tags: ["Work", "Rest"])
        journal.removeTag("Work")
        XCTAssertEqual(journal.entries[DayID.all[0]]?.tags, ["Rest"])
        XCTAssertFalse(journal.tags.contains("Work"))
        XCTAssertEqual(journal.addTag("rest"), "Rest")
    }

    func testCSVQuoting() {
        var journal = Journal()
        journal.entries[DayID.all[1]] = Entry(rating: 7, note: "a \"b\", c", tags: ["Work", "Rest"])
        journal.entries[DayID.all[0]] = Entry(rating: 5)
        XCTAssertEqual(String(decoding: journal.csv(), as: UTF8.self),
                       "date,rating,tags,note\r\n2027-01-01,5,\"\",\"\"\r\n2027-01-02,7,\"Work; Rest\",\"a \"\"b\"\", c\"\r\n")
    }
}
