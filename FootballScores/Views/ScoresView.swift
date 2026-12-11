import SwiftUI

struct ScoresView: View {
    @EnvironmentObject private var seasonStore: SeasonStore
    @StateObject private var viewModel = ScoresViewModel()
    @State private var showDatePicker = false
    @State private var crowdScoreGame: FootballGame?

    var body: some View {
        let season = seasonStore.selected
        let games = viewModel.scoreboard?.games ?? []

        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                if games.isEmpty {
                    statusPlaceholder(season: season)
                } else {
                    ForEach(games) { game in
                        Button {
                            if viewModel.supportsCrowdScores, game.allowsCrowdEntry {
                                crowdScoreGame = game
                            }
                        } label: {
                            GameRowView(
                                game: game,
                                showsCrowdHint: viewModel.supportsCrowdScores && game.allowsCrowdEntry
                            )
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(.secondarySystemGroupedBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .disabled(!(viewModel.supportsCrowdScores && game.allowsCrowdEntry))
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
        .navigationTitle("Scores")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                SeasonPicker()
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    viewModel.shiftDay(by: -1, season: season)
                } label: {
                    Image(systemName: "chevron.left")
                }
                .accessibilityLabel("Previous day")

                Button {
                    showDatePicker = true
                } label: {
                    Text(viewModel.selectedDate.formatted(date: .abbreviated, time: .omitted))
                        .font(.subheadline.weight(.medium))
                }

                Button {
                    viewModel.shiftDay(by: 1, season: season)
                } label: {
                    Image(systemName: "chevron.right")
                }
                .accessibilityLabel("Next day")
            }
        }
        .sheet(isPresented: $showDatePicker) {
            NavigationStack {
                DatePicker(
                    "Game date",
                    selection: Binding(
                        get: { viewModel.selectedDate },
                        set: { viewModel.pickDate($0, season: season) }
                    ),
                    in: season.scoreboardRange(),
                    displayedComponents: .date
                )
                .datePickerStyle(.graphical)
                .padding()
                .navigationTitle("Pick a date")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { showDatePicker = false }
                    }
                }
            }
            .presentationDetents([.medium, .large])
        }
        .refreshable {
            await viewModel.load(season: season)
        }
        .task(id: season.id) {
            await viewModel.applySeason(season)
        }
        .task(id: viewModel.selectedDate.timeIntervalSinceReferenceDate) {
            await viewModel.load(season: season)
        }
        .transaction { transaction in
            transaction.disablesAnimations = true
        }
        .sheet(item: $crowdScoreGame) { game in
            NavigationStack {
                SubmitCrowdScoreView(game: game, season: season) {
                    await viewModel.load(season: season)
                }
            }
            .presentationDetents([.medium, .large])
        }
    }

    @ViewBuilder
    private func statusPlaceholder(season: FootballSeason) -> some View {
        VStack(spacing: 14) {
            if viewModel.isLoading || viewModel.isResolvingGameDay {
                ProgressView("Loading \(season.label) scores…")
            } else if let message = viewModel.errorMessage {
                Image(systemName: "wifi.exclamationmark")
                    .font(.system(size: 36))
                    .foregroundStyle(.secondary)
                Text("Couldn't load scores")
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
                Text("No games this day")
                    .font(.headline)
                Text(
                    "No Kentucky football games on \(viewModel.selectedDate.formatted(date: .abbreviated, time: .omitted)) in the \(season.label) season."
                )
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

                if viewModel.supportsGameDayNavigation {
                    HStack(spacing: 12) {
                        Button("Previous game day") {
                            Task { await viewModel.jumpToGameDay(forward: false, season: season) }
                        }
                        .buttonStyle(.bordered)

                        Button("Next game day") {
                            Task { await viewModel.jumpToGameDay(forward: true, season: season) }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding(.top, 4)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
}