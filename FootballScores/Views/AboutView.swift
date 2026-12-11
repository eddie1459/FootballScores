import SwiftUI

struct AboutView: View {
    var body: some View {
        List {
            Section {
                Text("Browse Kentucky high school varsity football scores by date and season (last 10 years). Team rows open that season’s full schedule inside the app.")
            }
            Section("Official sources") {
                Link("KHSAA scoreboard", destination: URL(string: "https://khsaa.arbiterwebsites.com/sports/football/")!)
                Link("MaxPreps Kentucky football", destination: URL(string: "https://www.maxpreps.com/ky/football/scores/")!)
            }
            Section("Data") {
                Text("When the local scores API is running, Scores and Teams read from your Postgres backfill (see README). Otherwise the app falls back to the public MaxPreps Kentucky football site. KHSAA’s official scoreboard is a separate service operated with ArbiterSports.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("About")
    }
}