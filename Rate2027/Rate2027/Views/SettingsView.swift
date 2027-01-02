import CoreTransferable
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(JournalStore.self) private var store
    @Environment(\.openURL) private var openURL
    @AppStorage(Reminders.enabledKey) private var remindersOn = false
    @AppStorage(Reminders.minutesKey) private var reminderMinutes = Reminders.defaultMinutes

    @State private var isDenied = false
    @State private var isImporting = false
    @State private var pendingBackup: Journal?
    @State private var isConfirmingErase = false
    @State private var importError: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Daily reminder", isOn: $remindersOn)
                    if remindersOn {
                        DatePicker("Time", selection: reminderTime, displayedComponents: .hourAndMinute)
                    }
                } footer: {
                    Text("You only get a reminder on days you haven't rated yet.")
                }

                Section {
                    NavigationLink("Tags") { TagsSettings() }
                }

                Section {
                    ShareLink("Export spreadsheet (CSV)", item: CSVFile(journal: store.journal),
                              preview: SharePreview("Rate 2027.csv"))
                    ShareLink("Save backup", item: BackupFile(journal: store.journal),
                              preview: SharePreview("Rate 2027 backup.json"))
                    Button("Restore backup", systemImage: "arrow.counterclockwise") { isImporting = true }
                } header: {
                    Text("Your data")
                } footer: {
                    Text("Your ratings stay on this iPhone unless you export them. Save a backup now and then, and before you delete the app.")
                }

                Section {
                    Button("Erase everything", role: .destructive) { isConfirmingErase = true }
                }
            }
            .navigationTitle("Settings")
        }
        .tint(Theme.accent)
        .onChange(of: remindersOn) { _, isOn in
            Task {
                if isOn, await !Reminders.requestPermission() {
                    remindersOn = false
                    isDenied = true
                }
                await Reminders.reschedule(for: store)
            }
        }
        .onChange(of: reminderMinutes) { Task { await Reminders.reschedule(for: store) } }
        .alert("Notifications are off", isPresented: $isDenied) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Allow notifications for Rate 2027 to get a daily reminder.")
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.json]) { readBackup($0) }
        .alert("Replace your ratings?", isPresented: isPresent($pendingBackup), presenting: pendingBackup) { backup in
            Button("Replace", role: .destructive) { store.replace(with: backup) }
            Button("Cancel", role: .cancel) {}
        } message: { backup in
            Text("The backup has \(backup.entries.count) rated days. It replaces the \(store.journal.entries.count) on this iPhone.")
        }
        .alert("Couldn't restore", isPresented: isPresent($importError), presenting: importError) { _ in
            Button("OK", role: .cancel) {}
        } message: { Text($0) }
        .alert("Erase everything?", isPresented: $isConfirmingErase) {
            Button("Erase", role: .destructive) { store.replace(with: Journal()) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This deletes every rating, tag and note. You can't undo it without a backup.")
        }
    }

    private func isPresent<T>(_ value: Binding<T?>) -> Binding<Bool> {
        Binding { value.wrappedValue != nil } set: { if !$0 { value.wrappedValue = nil } }
    }

    private var reminderTime: Binding<Date> {
        let calendar = DayID.gregorian()
        return Binding {
            calendar.date(bySettingHour: reminderMinutes / 60, minute: reminderMinutes % 60, second: 0, of: Date()) ?? Date()
        } set: { date in
            let parts = calendar.dateComponents([.hour, .minute], from: date)
            reminderMinutes = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        }
    }

    private func readBackup(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let hasAccess = url.startAccessingSecurityScopedResource()
            defer { if hasAccess { url.stopAccessingSecurityScopedResource() } }
            pendingBackup = try Journal(data: Data(contentsOf: url))
        } catch {
            importError = error.localizedDescription
        }
    }
}

private struct TagsSettings: View {
    @Environment(JournalStore.self) private var store
    @State private var name = ""
    @State private var tagToDelete: String?

    var body: some View {
        List {
            Section {
                HStack {
                    TextField("New tag", text: $name).onSubmit(add)
                    Button("Add", action: add)
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            Section {
                ForEach(store.journal.tags, id: \.self) { Text($0) }
                    .onDelete { offsets in
                        guard let index = offsets.first else { return }
                        let tag = store.journal.tags[index]
                        if store.journal.entries.values.contains(where: { $0.tags.contains(tag) }) {
                            tagToDelete = tag
                        } else {
                            store.removeTag(tag)
                        }
                    }
            } footer: {
                Text("Swipe left on a tag to delete it.")
            }
        }
        .navigationTitle("Tags")
        .alert("Delete \(tagToDelete ?? "tag")?", isPresented: Binding { tagToDelete != nil } set: { if !$0 { tagToDelete = nil } },
               presenting: tagToDelete) { tag in
            Button("Delete", role: .destructive) { store.removeTag(tag) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("It's also removed from the days you used it on.")
        }
    }

    private func add() {
        store.addTag(name)
        name = ""
    }
}

private struct CSVFile: Transferable {
    let journal: Journal
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .commaSeparatedText) { $0.journal.csv() }
            .suggestedFileName("Rate 2027.csv")
    }
}

private struct BackupFile: Transferable {
    let journal: Journal
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { try $0.journal.encoded() }
            .suggestedFileName("Rate 2027 backup.json")
    }
}
