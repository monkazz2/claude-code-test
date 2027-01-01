import SwiftUI

struct YearView: View {
    private enum Mode: String, CaseIterable {
        case grid = "Whole year", months = "Months"
    }

    @Environment(JournalStore.self) private var store
    @State private var mode = Mode.grid
    @State private var openDay: DayID?

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 16) {
                        Picker("Layout", selection: $mode) {
                            ForEach(Mode.allCases, id: \.self) { Text($0.rawValue) }
                        }
                        .pickerStyle(.segmented)

                        switch mode {
                        case .grid:
                            Card {
                                YearGrid { openDay = $0 }
                                RatingLegend()
                            }
                        case .months:
                            ForEach(1...12, id: \.self) { month in
                                MonthCard(month: month) { openDay = $0 }.id(month)
                            }
                        }
                    }
                    .padding()
                }
                .onChange(of: mode) { _, mode in
                    if mode == .months, let month = store.today?.month { proxy.scrollTo(month, anchor: .top) }
                }
            }
            .background(Theme.background)
            .navigationTitle("2027")
        }
        .tint(Theme.accent)
        .sheet(item: $openDay) { DaySheet(day: $0) }
    }
}

/// Months across, days down: the whole year on one screen.
private struct YearGrid: View {
    @Environment(JournalStore.self) private var store
    let open: (DayID) -> Void

    var body: some View {
        Grid(horizontalSpacing: 3, verticalSpacing: 3) {
            GridRow {
                Text("").frame(width: 18)
                ForEach(1...12, id: \.self) { month in
                    Text(DayID.monthInitial(month)).frame(maxWidth: .infinity)
                        .accessibilityHidden(true)
                }
            }
            ForEach(1...31, id: \.self) { number in
                GridRow {
                    Text("\(number)").frame(width: 18, alignment: .trailing)
                        .accessibilityHidden(true)
                    ForEach(1...12, id: \.self) { month in
                        if let day = DayID(month: month, day: number) {
                            DayCell(day: day, showsNumber: false, height: 17, open: open)
                        } else {
                            Color.clear.frame(height: 17)
                        }
                    }
                }
            }
        }
        .font(.system(size: 10, weight: .medium).monospacedDigit())
        .foregroundStyle(.secondary)
    }
}

private struct MonthCard: View {
    @Environment(JournalStore.self) private var store
    let month: Int
    let open: (DayID) -> Void

    var body: some View {
        let order = DayID.weekdayOrder
        let days = DayID.all.filter { $0.month == month }
        let blanks = order.firstIndex(of: days[0].weekday) ?? 0
        let average = store.stats.byMonth[month - 1].average

        Card {
            HStack {
                Text(DayID.monthName(month)).font(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                if let average {
                    Text("Average \(average.oneDecimal)").font(.subheadline).foregroundStyle(.secondary)
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 7), spacing: 5) {
                ForEach(order, id: \.self) { weekday in
                    Text(DayID.gregorian().veryShortStandaloneWeekdaySymbols[weekday - 1])
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                ForEach(0..<blanks, id: \.self) { index in
                    Color.clear.frame(height: 42).id("blank\(index)")
                }
                ForEach(days) { DayCell(day: $0, showsNumber: true, height: 42, open: open) }
            }
        }
    }
}

private struct DayCell: View {
    @Environment(JournalStore.self) private var store
    let day: DayID
    let showsNumber: Bool
    let height: CGFloat
    let open: (DayID) -> Void

    var body: some View {
        let rating = store.entry(for: day)?.rating
        let isOpen = store.canRate(day)
        let shape = RoundedRectangle(cornerRadius: showsNumber ? 10 : 4, style: .continuous)

        Button { open(day) } label: {
            ZStack {
                if let rating {
                    shape.fill(Theme.color(for: rating))
                } else if isOpen {
                    // Missed days are outlined so they stand apart from a middling rating.
                    shape.strokeBorder(.tertiary, style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
                } else {
                    shape.fill(Theme.empty.opacity(0.5))
                }
                if showsNumber {
                    Text("\(day.day)")
                        .font(.subheadline.weight(.medium).monospacedDigit())
                        .foregroundStyle(rating.map(Theme.ink) ?? .secondary)
                }
                if day == store.today {
                    shape.strokeBorder(.primary, lineWidth: 2)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isOpen)
        .accessibilityLabel(day.longName)
        .accessibilityValue(rating.map { "Rated \($0)" } ?? (isOpen ? "Not rated" : "Not here yet"))
    }
}

struct RatingLegend: View {
    var body: some View {
        HStack(spacing: 3) {
            ForEach(Entry.ratings, id: \.self) { rating in
                Text("\(rating)")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Theme.ink(for: rating))
                    .frame(maxWidth: .infinity, minHeight: 20)
                    .background(Theme.color(for: rating), in: RoundedRectangle(cornerRadius: 4))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Colour scale from 1, red, to 10, blue")
    }
}
