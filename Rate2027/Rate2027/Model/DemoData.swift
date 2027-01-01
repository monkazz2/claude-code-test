#if DEBUG
import Foundation

/// Made-up ratings for previews and screenshots. Debug builds only, never saved to disk.
/// Run with the launch arguments `-demo -today 2027-09-18`.
enum DemoData {
    static func journal(through last: DayID) -> Journal {
        var journal = Journal()
        var seed: UInt64 = 2027
        func random() -> Double {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Double(seed >> 33) / Double(UInt64(1) << 31)
        }
        for day in DayID.all.prefix(last.ordinal) where random() > 0.05 || day.ordinal > last.ordinal - 12 {
            var score = 5.8 + 1.3 * sin(Double(day.ordinal - 60) / 58) + (day.isWeekend ? 1.1 : 0) + (random() - 0.5) * 4.5
            var tags: [String] = []
            for (tag, chance, effect) in [("Friends", 0.22, 1.0), ("Exercise", 0.3, 0.6), ("Work", 0.45, -0.3),
                                          ("Bad sleep", 0.15, -1.4), ("Outdoors", 0.2, 0.8), ("Stress", 0.13, -1.2)]
            where random() < chance {
                tags.append(tag)
                score += effect
            }
            let rating = min(10, max(1, Int(score.rounded())))
            let note = rating == 10 ? "One to remember." : ""
            journal.entries[day] = Entry(rating: rating, note: note, tags: tags)
        }
        return journal
    }

    @MainActor
    static func storeFromLaunchArguments() -> JournalStore? {
        guard ProcessInfo.processInfo.arguments.contains("-demo") else { return nil }
        let iso = UserDefaults.standard.string(forKey: "today") ?? "2027-09-18"
        return store(today: DayID(iso: iso) ?? DayID.all[260])
    }

    @MainActor
    static func store(today: DayID = DayID.all[260]) -> JournalStore {
        let store = JournalStore(fileURL: nil, now: { today.date })
        store.replace(with: journal(through: today))
        return store
    }
}
#endif
