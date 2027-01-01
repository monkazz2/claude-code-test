import SwiftUI

struct TodayView: View {
    @Environment(JournalStore.self) private var store
    @Binding var tab: AppTab
    @State private var openDay: DayID?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    switch store.phase {
                    case .before(let days):
                        ContentUnavailableView("2027 starts in \(days) \(days == 1 ? "day" : "days")",
                                               systemImage: "calendar",
                                               description: Text("Come back on 1 January to rate your first day."))
                    case .during(let day):
                        progress(day)
                        DayEditor(day: day)
                    case .after:
                        Card(title: "That was 2027", subtitle: "You rated \(store.stats.count) of 365 days.") {
                            Button("See your year in stats") { tab = .stats }
                                .buttonStyle(.borderedProminent)
                        }
                    }
                    missed
                }
                .padding()
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.background)
            .navigationTitle(store.today?.longName ?? "Rate 2027")
        }
        .tint(Theme.accent)
        .sheet(item: $openDay) { DaySheet(day: $0) }
    }

    private func progress(_ day: DayID) -> some View {
        let streak = store.stats.currentStreak
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Day \(day.ordinal) of 365")
                Spacer()
                if streak > 0 {
                    Label("\(streak)-day streak", systemImage: "flame.fill")
                }
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.secondary)
            ProgressView(value: Double(day.ordinal), total: 365)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private var missed: some View {
        let days = store.missedDays
        if !days.isEmpty {
            Card(title: days.count == 1 ? "1 day to catch up on" : "\(days.count) days to catch up on") {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(days.prefix(30)) { day in
                            Button(day.mediumName) { openDay = day }
                                .buttonStyle(.bordered)
                                .buttonBorderShape(.capsule)
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
    }
}
