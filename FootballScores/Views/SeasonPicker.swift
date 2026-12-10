import SwiftUI

struct SeasonPicker: View {
    @EnvironmentObject private var seasonStore: SeasonStore

    var body: some View {
        Menu {
            Picker("Season", selection: $seasonStore.selected) {
                ForEach(seasonStore.seasons) { season in
                    Text(season.label).tag(season)
                }
            }
        } label: {
            Label(seasonStore.selected.shortLabel, systemImage: "calendar")
                .labelStyle(.titleAndIcon)
        }
        .accessibilityLabel("Football season \(seasonStore.selected.label)")
    }
}