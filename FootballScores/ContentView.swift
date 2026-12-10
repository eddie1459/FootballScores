import SwiftUI

struct ContentView: View {
    var body: some View {
        TabView {
            ScoresView()
                .tabItem {
                    Label("Scores", systemImage: "sportscourt.fill")
                }

            NavigationStack {
                AboutView()
            }
            .tabItem {
                Label("About", systemImage: "info.circle")
            }
        }
    }
}