import SwiftUI

struct SeasonPicker: View {
    @EnvironmentObject private var seasonStore: SeasonStore
    @State private var isSheetPresented = false
    @State private var seasonToApplyOnDismiss: FootballSeason?

    var body: some View {
        Button {
            isSheetPresented = true
        } label: {
            Label(seasonStore.selected.shortLabel, systemImage: "calendar")
                .labelStyle(.titleAndIcon)
        }
        .accessibilityLabel("Football season \(seasonStore.selected.label)")
        .sheet(isPresented: $isSheetPresented, onDismiss: applySeasonIfNeeded) {
            SeasonPickerSheet(
                seasons: seasonStore.seasons,
                selected: seasonStore.selected
            ) { season in
                seasonToApplyOnDismiss = season
                isSheetPresented = false
            }
        }
    }

    private func applySeasonIfNeeded() {
        guard let season = seasonToApplyOnDismiss else { return }
        seasonToApplyOnDismiss = nil
        guard season.id != seasonStore.selected.id else { return }

        Task { @MainActor in
            await Task.yield()
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                seasonStore.selected = season
            }
        }
    }
}

private struct SeasonPickerSheet: View {
    let seasons: [FootballSeason]
    let selected: FootballSeason
    let onPick: (FootballSeason) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(seasons) { season in
                Button {
                    onPick(season)
                } label: {
                    HStack {
                        Text(season.label)
                            .foregroundStyle(.primary)
                        Spacer()
                        if season.id == selected.id {
                            Image(systemName: "checkmark")
                                .foregroundStyle(Color.accentColor)
                        }
                    }
                }
            }
            .navigationTitle("Season")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}