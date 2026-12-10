import SwiftUI

struct ScoresView: View {
    @EnvironmentObject private var seasonStore: SeasonStore
    @StateObject private var viewModel = ScoresViewModel()

    var body: some View {
        NavigationStack {
            Group {
                if viewModel.isLoading, viewModel.scoreboard == nil {
                    ProgressView("Loading scores…")
                } else if let message = viewModel.errorMessage, viewModel.scoreboard == nil {
                    ContentUnavailableView {
                        Label("Couldn’t load scores", systemImage: "wifi.exclamationmark")
                    } description: {
                        Text(message)
                    } actions: {
                        Button("Try again") {
                            Task { await viewModel.load() }
                        }
                    }
                } else if let board = viewModel.scoreboard, board.games.isEmpty {
                    ContentUnavailableView {
                        Label("No games", systemImage: "sportscourt")
                    } description: {
                        Text("There are no Kentucky high school football games listed for this date. Try a Friday in August–November during the season.")
                    } actions: {
                        Button("Browse this season") {
                            viewModel.jumpToSeasonDefault(seasonStore.selected)
                        }
                    }
                } else if let board = viewModel.scoreboard {
                    List(board.games) { game in
                        GameRowView(game: game)
                    }
                    .listStyle(.insetGrouped)
                    .overlay(alignment: .bottom) {
                        if viewModel.isLoading {
                            ProgressView()
                                .padding()
                                .background(.thinMaterial, in: Capsule())
                                .padding(.bottom, 8)
                        }
                    }
                }
            }
            .navigationTitle("KY Football")
            .toolbar {
                ToolbarItemGroup(placement: .topBarLeading) {
                    SeasonPicker()
                    Button {
                        viewModel.shiftDay(by: -1)
                    } label: {
                        Image(systemName: "chevron.left")
                    }
                    .accessibilityLabel("Previous day")
                }
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 2) {
                        Text(viewModel.formattedDate)
                            .font(.subheadline.weight(.semibold))
                        Text(seasonStore.selected.label)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        if let count = viewModel.scoreboard?.gameCount {
                            Text("\(count) game\(count == 1 ? "" : "s")")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        viewModel.shiftDay(by: 1)
                    } label: {
                        Image(systemName: "chevron.right")
                    }
                    .accessibilityLabel("Next day")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if let range = seasonStore.selected.scoresDateRange(calendar: .current) {
                        DatePicker(
                            "",
                            selection: $viewModel.selectedDate,
                            in: range,
                            displayedComponents: .date
                        )
                        .labelsHidden()
                    } else {
                        DatePicker(
                            "",
                            selection: $viewModel.selectedDate,
                            displayedComponents: .date
                        )
                        .labelsHidden()
                    }
                }
            }
            .refreshable {
                await viewModel.load()
            }
            .task(id: seasonStore.selected.id) {
                viewModel.applySeason(seasonStore.selected)
            }
            .task(id: viewModel.selectedDate) {
                await viewModel.load()
            }
        }
    }
}