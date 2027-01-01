import Charts
import SwiftUI

struct StatsView: View {
    @Environment(JournalStore.self) private var store
    @State private var openDay: DayID?

    var body: some View {
        let stats = store.stats
        NavigationStack {
            Group {
                if stats.isEmpty {
                    ContentUnavailableView("No stats yet", systemImage: "chart.bar",
                                           description: Text("Rate your first day and your numbers will show up here."))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollViewReader { proxy in
                        ScrollView {
                            VStack(spacing: 16) {
                                OverviewCard(stats: stats)
                                TrendCard(stats: stats).id("trend")
                                DistributionCard(stats: stats)
                                MonthsCard(stats: stats).id("months")
                                WeekdaysCard(stats: stats)
                                TagsCard(stats: stats).id("tags")
                                StreaksCard(stats: stats)
                                HighlightsCard(stats: stats).id("highlights")
                                DayListCard(title: "Best days", days: stats.bestDays(5)) { openDay = $0 }
                                DayListCard(title: "Toughest days", days: stats.worstDays(5)) { openDay = $0 }
                            }
                            .padding()
                        }
                        #if DEBUG
                        .task {
                            // Lets screenshots show the lower half: `-section tags`
                            if let section = UserDefaults.standard.string(forKey: "section") {
                                proxy.scrollTo(section, anchor: .top)
                            }
                        }
                        #endif
                    }
                }
            }
            .background(Theme.background)
            .navigationTitle("Stats")
        }
        .tint(Theme.accent)
        .sheet(item: $openDay) { DaySheet(day: $0) }
    }
}

private struct StatTile: View {
    let value: String
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.system(.title2, design: .rounded, weight: .bold))
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(.footnote).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct StatRow: View {
    let label: String
    let value: String
    var detail: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(value).fontWeight(.semibold)
                if let detail { Text(detail).font(.footnote).foregroundStyle(.secondary) }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct OverviewCard: View {
    let stats: YearStats

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 2) {
                Text("Average day").font(.subheadline).foregroundStyle(.secondary)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(stats.average?.formatted(.number.precision(.fractionLength(2))) ?? "–")
                        .font(.system(size: 54, weight: .bold, design: .rounded))
                    Text("out of 10").foregroundStyle(.secondary)
                }
                if let change = stats.recentChange {
                    Label(abs(change) < 0.05 ? "Level with the 30 days before"
                          : "\(abs(change).oneDecimal) \(change > 0 ? "higher" : "lower") than the 30 days before",
                          systemImage: abs(change) < 0.05 ? "arrow.right" : change > 0 ? "arrow.up.right" : "arrow.down.right")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Last 30 days: \(change.signed) compared with the 30 days before")
                }
            }
            .accessibilityElement(children: .combine)
            Divider()
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .top), count: 3), alignment: .leading, spacing: 16) {
                StatTile(value: "\(stats.count)", label: "Days rated")
                StatTile(value: stats.completion.percent, label: "Of days so far")
                StatTile(value: stats.median?.formatted(.number.precision(.fractionLength(0...1))) ?? "–", label: "Median")
                StatTile(value: stats.goodShare.percent, label: "Good (7+)")
                StatTile(value: stats.lowShare.percent, label: "Low (4 or less)")
                StatTile(value: stats.spread.map { "±\($0.oneDecimal)" } ?? "–", label: "Typical swing")
            }
        }
    }
}

private struct TrendCard: View {
    let stats: YearStats
    @State private var selection: Int?

    private var lastDay: Int { max(stats.elapsedDays, 31) }

    private var monthStarts: [Int] {
        (1...12).compactMap { DayID(month: $0, day: 1)?.ordinal }.filter { $0 <= lastDay }
    }

    var body: some View {
        let trend = stats.trend
        Card(title: "Trend", subtitle: caption(trend)) {
            if trend.isEmpty {
                Text("Rate at least 3 days within a week to see your trend.")
                    .font(.subheadline).foregroundStyle(.secondary)
            } else {
                Chart {
                    ForEach(stats.days, id: \.day) { item in
                        PointMark(x: .value("Day", item.day.ordinal), y: .value("Rating", item.entry.rating))
                            .symbolSize(10)
                            .foregroundStyle(.gray.opacity(0.35))
                    }
                    ForEach(trend) { point in
                        LineMark(x: .value("Day", point.day.ordinal), y: .value("7-day average", point.value),
                                 series: .value("Stretch", point.segment))
                            .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                            .foregroundStyle(Theme.accent)
                    }
                    if let selection {
                        RuleMark(x: .value("Day", selection))
                            .lineStyle(StrokeStyle(lineWidth: 1))
                            .foregroundStyle(.secondary)
                    }
                }
                .chartXScale(domain: 1...lastDay)
                .chartYScale(domain: 0.5...10.5)
                .chartYAxis { AxisMarks(values: [1, 4, 7, 10]) }
                .chartXAxis {
                    AxisMarks(values: monthStarts) { value in
                        AxisGridLine()
                        AxisValueLabel(anchor: .topLeading) {
                            if let ordinal = value.as(Int.self), let day = DayID(ordinal: ordinal) {
                                Text(monthStarts.count > 6 ? DayID.monthInitial(day.month) : DayID.monthAbbreviation(day.month))
                            }
                        }
                    }
                }
                .chartXSelection(value: $selection)
                .frame(height: 190)
            }
        }
    }

    private func caption(_ trend: [YearStats.TrendPoint]) -> String {
        guard let selection, let day = DayID(ordinal: selection) else {
            return "Dots are days, the line is the 7-day average"
        }
        let rating = stats.days.first { $0.day == day }.map { "rated \($0.entry.rating)" } ?? "not rated"
        let average = trend.first { $0.day == day }.map { ", 7-day average \($0.value.oneDecimal)" } ?? ""
        return "\(day.shortName): \(rating)\(average)"
    }
}

private struct DistributionCard: View {
    let stats: YearStats

    var body: some View {
        let counts = stats.distribution
        Card(title: "How often you gave each rating") {
            Chart(Entry.ratings, id: \.self) { rating in
                BarMark(x: .value("Rating", String(rating)), y: .value("Days", counts[rating - 1]), width: .ratio(0.75))
                    .foregroundStyle(Theme.accent)
                    .cornerRadius(4)
                    .annotation(position: .top, spacing: 3) {
                        if counts[rating - 1] > 0 { BarLabel("\(counts[rating - 1])") }
                    }
            }
            .chartXScale(domain: Entry.ratings.map(String.init))
            .chartYAxis(.hidden)
            .chartXAxis { AxisMarks { AxisValueLabel() } }
            .frame(height: 160)
        }
    }
}

private struct BarLabel: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
    }
}

/// Average ratings on a fixed 0–10 scale, so bars compare fairly between cards.
private struct AverageBars: View {
    let items: [(label: String, name: String, bucket: YearStats.Bucket)]

    var body: some View {
        Chart(items, id: \.bucket.id) { item in
            if let average = item.bucket.average {
                BarMark(x: .value("Period", item.name), y: .value("Average", average), width: .ratio(0.75))
                    .foregroundStyle(Theme.accent)
                    .cornerRadius(4)
                    .annotation(position: .top, spacing: 3) { BarLabel(average.oneDecimal) }
            }
        }
        .chartXScale(domain: items.map(\.name))
        .chartYScale(domain: 0...11)
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks { value in
                AxisValueLabel {
                    if let name = value.as(String.self) { Text(items.first { $0.name == name }?.label ?? name) }
                }
            }
        }
        .frame(height: 160)
    }
}

private struct MonthsCard: View {
    let stats: YearStats

    var body: some View {
        let months = stats.byMonth
        let rated = months.filter { $0.average != nil }
        let best = rated.max { ($0.average ?? 0) < ($1.average ?? 0) }
        Card(title: "Average by month",
             subtitle: rated.count > 1 ? best.map { "\(DayID.monthName($0.id)) is your best month so far" } : nil) {
            AverageBars(items: months.map { (DayID.monthInitial($0.id), DayID.monthName($0.id), $0) })
        }
    }
}

private struct WeekdaysCard: View {
    let stats: YearStats

    var body: some View {
        let buckets = stats.byWeekday
        let symbols = DayID.gregorian().standaloneWeekdaySymbols
        let short = DayID.gregorian().shortStandaloneWeekdaySymbols
        Card(title: "Average by weekday") {
            AverageBars(items: DayID.weekdayOrder.map { (short[$0 - 1], symbols[$0 - 1], buckets[$0 - 1]) })
            if let weekend = stats.weekend, let weekdays = stats.weekdays {
                Divider()
                HStack {
                    StatTile(value: weekdays.oneDecimal, label: "Monday to Friday")
                    StatTile(value: weekend.oneDecimal, label: "Weekends")
                }
            }
        }
    }
}

private struct TagsCard: View {
    let stats: YearStats

    var body: some View {
        let impacts = stats.tagImpacts
        Card(title: "What goes with better days",
             subtitle: impacts.isEmpty ? nil : "Average with each tag, compared with days without it") {
            if impacts.isEmpty {
                Text("Use a tag on at least 3 days to see how those days compare.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(impacts) { impact in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(impact.tag)
                        Text("\(impact.count) days, average \(impact.average.oneDecimal)")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Label(impact.difference.signed,
                          systemImage: abs(impact.difference) < 0.05 ? "equal" : impact.difference > 0 ? "arrow.up" : "arrow.down")
                        .font(.body.weight(.semibold).monospacedDigit())
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

private struct StreaksCard: View {
    let stats: YearStats

    var body: some View {
        Card(title: "Streaks") {
            StatRow(label: "Rating streak now", value: length(stats.currentStreak))
            run("Longest rating streak", stats.longestStreak)
            run("Longest good run (7+)", stats.longestGoodRun)
            run("Longest low run (4 or less)", stats.longestLowRun)
        }
    }

    private func length(_ days: Int) -> String { days == 1 ? "1 day" : "\(days) days" }

    private func run(_ label: String, _ run: YearStats.Run?) -> some View {
        StatRow(label: label, value: run.map { length($0.length) } ?? "None yet",
                detail: run.map { $0.length == 1 ? $0.start.shortName : "\($0.start.shortName) – \($0.end.shortName)" })
    }
}

private struct HighlightsCard: View {
    let stats: YearStats

    var body: some View {
        if stats.bestWeek != nil || stats.biggestRise != nil || stats.biggestDrop != nil {
            Card(title: "Highs and lows") {
                if let best = stats.bestWeek, let worst = stats.worstWeek {
                    week("Best 7 days", best)
                    week("Toughest 7 days", worst)
                }
                if let rise = stats.biggestRise { swing("Biggest jump overnight", rise) }
                if let drop = stats.biggestDrop { swing("Biggest drop overnight", drop) }
            }
        }
    }

    private func week(_ label: String, _ window: YearStats.Window) -> some View {
        StatRow(label: label, value: window.average.oneDecimal,
                detail: "\(window.start.shortName) – \((window.start.advanced(by: 6) ?? window.start).shortName)")
    }

    private func swing(_ label: String, _ swing: YearStats.Swing) -> some View {
        StatRow(label: label, value: swing.change.formatted(.number.sign(strategy: .always())), detail: swing.day.mediumName)
    }
}

private struct DayListCard: View {
    let title: String
    let days: [(day: DayID, entry: Entry)]
    let open: (DayID) -> Void

    var body: some View {
        Card(title: title) {
            ForEach(days, id: \.day) { item in
                Button { open(item.day) } label: {
                    HStack(spacing: 12) {
                        RatingBadge(rating: item.entry.rating)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.day.mediumName)
                            if !item.entry.note.isEmpty {
                                Text(item.entry.note).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}
