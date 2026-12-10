import SwiftUI

struct TeamScheduleView: View {
    @EnvironmentObject private var seasonStore: SeasonStore
    let team: SchoolTeam

    @StateObject private var viewModel = TeamScheduleViewModel()

    var body: some View {
        Group {
            if viewModel.isLoading, viewModel.games.isEmpty {
                ProgressView("Loading schedule…")
            } else if let message = viewModel.errorMessage, viewModel.games.isEmpty {
                ContentUnavailableView {
                    Label("Couldn’t load schedule", systemImage: "wifi.exclamationmark")
                } description: {
                    Text(message)
                } actions: {
                    Button("Try again") {
                        Task { await reload(force: true) }
                    }
                }
            } else if viewModel.games.isEmpty {
                ContentUnavailableView {
                    Label("No games", systemImage: "sportscourt")
                } description: {
                    Text("No schedule is posted for \(team.name) in the \(seasonStore.selected.label) season.")
                }
            } else {
                List(viewModel.games) { game in
                    TeamScheduleGameRow(game: game)
                }
                .listStyle(.insetGrouped)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                VStack(spacing: 2) {
                    Text(team.name)
                        .font(.headline)
                    Text("\(seasonStore.selected.label) · \(team.city)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            ToolbarItem(placement: .topBarLeading) {
                SeasonPicker()
            }
            if let record = viewModel.record {
                ToolbarItem(placement: .topBarTrailing) {
                    Text(record)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .refreshable {
            await reload(force: true)
        }
        .task(id: taskID) {
            await reload(force: false)
        }
    }

    private var taskID: String {
        "\(team.id)-\(seasonStore.selected.id)"
    }

    private func reload(force: Bool) async {
        await viewModel.load(team: team, season: seasonStore.selected, forceRefresh: force)
    }
}

private struct TeamScheduleGameRow: View {
    let game: TeamScheduleGame

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(game.date.formatted(date: .abbreviated, time: .omitted))
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text(game.detail.uppercased())
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("vs \(game.opponentName)")
                        .font(.body)
                    if !game.homeAway.label.isEmpty {
                        Text(game.homeAway.label)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if let result = game.result {
                    Text("\(result) \(game.scoreLine)")
                        .font(.title3.monospacedDigit().weight(.semibold))
                } else {
                    Text(game.scoreLine)
                        .font(.title3)
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .padding(.vertical, 2)
    }
}