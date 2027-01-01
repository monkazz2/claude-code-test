import SwiftUI

enum AppTab: String {
    case today, year, stats, settings
}

struct RootView: View {
    @Environment(JournalStore.self) private var store
    @State private var tab = RootView.initialTab

    var body: some View {
        TabView(selection: $tab) {
            TodayView(tab: $tab)
                .tabItem { Label("Today", systemImage: "sun.max.fill") }
                .tag(AppTab.today)
            YearView()
                .tabItem { Label("Year", systemImage: "square.grid.3x3.fill") }
                .tag(AppTab.year)
            StatsView()
                .tabItem { Label("Stats", systemImage: "chart.bar.fill") }
                .tag(AppTab.stats)
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape.fill") }
                .tag(AppTab.settings)
        }
        .alert("Something went wrong", isPresented: hasProblem) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(store.problem ?? "")
        }
    }

    private var hasProblem: Binding<Bool> {
        Binding { store.problem != nil } set: { if !$0 { store.problem = nil } }
    }

    private static var initialTab: AppTab {
        #if DEBUG
        if let name = UserDefaults.standard.string(forKey: "tab"), let tab = AppTab(rawValue: name) { return tab }
        #endif
        return .today
    }
}

#if DEBUG
#Preview {
    RootView().environment(DemoData.store())
}
#endif
