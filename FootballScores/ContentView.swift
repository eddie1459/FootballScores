import SwiftUI

struct ContentView: View {
    @StateObject private var seasonStore = SeasonStore()

    var body: some View {
        TabView {
            NavigationStack {
                ScoresView()
            }
            .tabItem {
                Label("Scores", systemImage: "sportscourt.fill")
            }

            TeamsView()
                .tabItem {
                    Label("Teams", systemImage: "list.bullet")
                }

            NavigationStack {
                AboutView()
            }
            .tabItem {
                Label("About", systemImage: "info.circle")
            }
        }
        .environmentObject(seasonStore)
    }
}