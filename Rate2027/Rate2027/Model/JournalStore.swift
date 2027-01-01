import Foundation
import Observation

/// Owns the journal and keeps it on disk as one JSON file in Documents.
@MainActor
@Observable
final class JournalStore {
    private(set) var journal = Journal()
    private(set) var phase: YearPhase
    /// Shown to the user as an alert.
    var problem: String?

    /// `nil` keeps everything in memory (previews and demo data).
    @ObservationIgnored private let fileURL: URL?
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private var pendingSave: Task<Void, Never>?
    @ObservationIgnored private var hasUnsavedChanges = false
    /// False while an existing file couldn't be read. Saving then would wipe it.
    private(set) var isLoaded = false

    init(fileURL: URL?, now: @escaping () -> Date = { Date() }) {
        self.fileURL = fileURL
        self.now = now
        phase = YearPhase(now: now())
        load()
    }

    // MARK: Reading

    var today: DayID? { phase.today }
    var stats: YearStats { YearStats(entries: journal.entries, elapsedDays: phase.elapsedDays) }

    func entry(for day: DayID) -> Entry? { journal.entries[day] }
    func canRate(_ day: DayID) -> Bool { isLoaded && day.ordinal <= phase.elapsedDays }

    /// Past days without a rating, newest first. Today isn't missed yet.
    var missedDays: [DayID] {
        let past = phase.today.map { $0.ordinal - 1 } ?? phase.elapsedDays
        return DayID.all.prefix(past).filter { journal.entries[$0] == nil }.reversed()
    }

    /// Call when the app comes to the front or the date changes.
    func refresh() {
        let current = YearPhase(now: now())
        if current != phase { phase = current }
        if !isLoaded { load() }
    }

    // MARK: Editing

    func rate(_ day: DayID, _ rating: Int) {
        guard canRate(day), Entry.ratings.contains(rating) else { return }
        change { $0.entries[day, default: Entry(rating: rating)].rating = rating }
    }

    func setNote(_ note: String, for day: DayID) {
        change { $0.entries[day]?.note = note }
    }

    func toggleTag(_ tag: String, for day: DayID) {
        change { journal in
            guard var entry = journal.entries[day] else { return }
            if entry.tags.contains(tag) { entry.tags.removeAll { $0 == tag } } else { entry.tags.append(tag) }
            journal.entries[day] = entry
        }
    }

    func clear(_ day: DayID) { change { $0.entries[day] = nil } }

    @discardableResult
    func addTag(_ name: String) -> String? {
        var added: String?
        change { added = $0.addTag(name) }
        return added
    }

    func removeTag(_ name: String) { change { $0.removeTag(name) } }

    /// Used by restore and erase.
    func replace(with journal: Journal) {
        change { $0 = journal }
        flush()
    }

    private func change(_ edit: (inout Journal) -> Void) {
        guard isLoaded else { return }
        var copy = journal
        edit(&copy)
        guard copy != journal else { return }
        journal = copy
        hasUnsavedChanges = true
        // Wait for a pause in typing before writing.
        pendingSave?.cancel()
        pendingSave = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 400_000_000)
            if !Task.isCancelled { self?.flush() }
        }
    }

    // MARK: Disk

    /// Writes any pending change right now. Call before the app goes to the background.
    func flush() {
        pendingSave?.cancel()
        guard hasUnsavedChanges, isLoaded else { return }
        guard let fileURL else {
            hasUnsavedChanges = false
            return
        }
        do {
            try journal.encoded().write(to: fileURL, options: .atomic)
            hasUnsavedChanges = false
        } catch {
            problem = "Your latest change couldn't be saved. \(error.localizedDescription)"
        }
    }

    private func load() {
        guard let fileURL, FileManager.default.fileExists(atPath: fileURL.path) else {
            isLoaded = true
            return
        }
        let data: Data
        do {
            data = try Data(contentsOf: fileURL)
        } catch {
            problem = "Your ratings couldn't be opened, so editing is off to protect them. Close and reopen the app to try again."
            return
        }
        do {
            journal = try Journal(data: data)
            isLoaded = true
        } catch {
            // Keep the unreadable file instead of overwriting it.
            let stamp = Int(now().timeIntervalSince1970)
            let copy = fileURL.deletingLastPathComponent().appending(path: "journal-damaged-\(stamp).json")
            do {
                try FileManager.default.moveItem(at: fileURL, to: copy)
                isLoaded = true
                problem = "Your saved ratings were damaged. They were set aside as \(copy.lastPathComponent) and you're starting with an empty year. You can restore a backup in Settings."
            } catch {
                problem = "Your saved ratings are damaged and couldn't be set aside, so editing is off to protect them."
            }
        }
    }
}
