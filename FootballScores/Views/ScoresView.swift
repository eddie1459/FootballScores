import SwiftUI

struct ScoresView: View {
    @EnvironmentObject private var seasonStore: SeasonStore
    @StateObject private var viewModel = ScoresViewModel()
    var body: some View {
        let season = seasonStore.selected
        let games = viewModel.scoreboard?.games ?? []

        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                if games.isEmpty {
                    statusPlaceholder(season: season)
                } else {
                    ForEach(games) { game in
                        GameRowView(game: game)
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(.secondarySystemGroupedBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }

                    if viewModel.isLoading {
                        HStack {
                            Spacer()
                            ProgressView()
                            Spacer()
                        }
                        .padding(.vertical, 8)
                    }
                }
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("KHSAA Finals")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                SeasonPicker()
            }
        }
        .refreshable {
            await viewModel.load(season: season)
        }
        .task(id: season.id) {
            await viewModel.load(season: season)
        }
        .transaction { transaction in
            transaction.disablesAnimations = true
        }
    }

    @ViewBuilder
    private func statusPlaceholder(season: FootballSeason) -> some View {
        VStack(spacing: 14) {
            if viewModel.isLoading {
                ProgressView("Loading \(season.label) finals…")
            } else if let message = viewModel.errorMessage {
                Image(systemName: "wifi.exclamationmark")
                    .font(.system(size: 36))
                    .foregroundStyle(.secondary)
                Text("Couldn’t load scores")
                    .font(.headline)
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button("Try again") {
                    Task { await viewModel.load(season: season) }
                }
                .buttonStyle(.borderedProminent)
            } else {
                Image(systemName: "sportscourt")
                    .font(.system(size: 36))
                    .foregroundStyle(.secondary)
                Text("No games")
                    .font(.headline)
                Text("KHSAA state championship scores are not available for the \(season.label) season on MaxPreps yet.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
}