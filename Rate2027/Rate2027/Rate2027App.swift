import SwiftUI

@main
struct Rate2027App: App {
    @State private var store: JournalStore
    @Environment(\.scenePhase) private var scenePhase

    private static var journalURL: URL { .documentsDirectory.appending(path: "journal.json") }

    init() {
        #if DEBUG
        _store = State(initialValue: DemoData.storeFromLaunchArguments() ?? JournalStore(fileURL: Self.journalURL))
        #else
        _store = State(initialValue: JournalStore(fileURL: Self.journalURL))
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
                    store.refresh()
                }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                store.refresh()
            } else {
                store.flush()
            }
            Task { await Reminders.reschedule(for: store) }
        }
    }
}
