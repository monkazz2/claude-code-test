import Foundation

struct Entry: Codable, Equatable {
    static let ratings = 1...10

    var rating: Int
    var note = ""
    var tags: [String] = []
}

enum RatingWord {
    private static let words = ["Awful", "Bad", "Rough", "Meh", "Okay", "Decent", "Good", "Great", "Amazing", "Perfect"]
    static func text(for rating: Int) -> String {
        Entry.ratings.contains(rating) ? words[rating - 1] : ""
    }
}

enum JournalError: LocalizedError {
    case notABackup

    var errorDescription: String? {
        "This file isn't a Rate 2027 backup, or it contains days or ratings that aren't valid."
    }
}

/// Everything the user has entered. This is also the on-disk and backup format.
struct Journal: Equatable {
    static let defaultTags = ["Friends", "Family", "Work", "Exercise", "Outdoors", "Travel",
                              "Creative", "Rest", "Good sleep", "Bad sleep", "Stress", "Sick"]

    var entries: [DayID: Entry] = [:]
    var tags = Journal.defaultTags

    private struct File: Codable {
        var version: Int
        var tags: [String]
        var entries: [String: Entry]
    }

    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let days = Dictionary(uniqueKeysWithValues: entries.map { ($0.key.iso, $0.value) })
        return try encoder.encode(File(version: 1, tags: tags, entries: days))
    }

    init() {}

    init(data: Data) throws {
        guard let file = try? JSONDecoder().decode(File.self, from: data), file.version == 1 else {
            throw JournalError.notABackup
        }
        for (key, entry) in file.entries {
            guard let day = DayID(iso: key), Entry.ratings.contains(entry.rating) else {
                throw JournalError.notABackup
            }
            entries[day] = entry
        }
        tags = file.tags
    }

    /// Adds a tag unless it's blank or already there (ignoring case).
    /// Returns the tag's stored spelling.
    mutating func addTag(_ raw: String) -> String? {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        if let existing = tags.first(where: { $0.lowercased() == name.lowercased() }) { return existing }
        tags.append(name)
        return name
    }

    /// Removes a tag from the list and from every day that used it.
    mutating func removeTag(_ name: String) {
        tags.removeAll { $0 == name }
        for day in Array(entries.keys) { entries[day]?.tags.removeAll { $0 == name } }
    }

    func csv() -> Data {
        func quote(_ text: String) -> String { "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        var lines = ["date,rating,tags,note"]
        for (day, entry) in entries.sorted(by: { $0.key < $1.key }) {
            lines.append("\(day.iso),\(entry.rating),\(quote(entry.tags.joined(separator: "; "))),\(quote(entry.note))")
        }
        return Data((lines.joined(separator: "\r\n") + "\r\n").utf8)
    }
}
