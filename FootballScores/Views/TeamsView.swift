import SwiftUI

struct TeamsView: View {
    @EnvironmentObject private var seasonStore: SeasonStore
    @StateObject private var viewModel = TeamsViewModel()

    var body: some View {
        NavigationStack {
            Group {
                if viewModel.isLoading, viewModel.teams.isEmpty {
                    ProgressView("Loading teams…")
                } else if let message = viewModel.errorMessage, viewModel.teams.isEmpty {
                    ContentUnavailableView {
                        Label("Couldn’t load teams", systemImage: "wifi.exclamationmark")
                    } description: {
                        Text(message)
                    } actions: {
                        Button("Try again") {
                            Task { await viewModel.load(forceRefresh: true) }
                        }
                    }
                } else if viewModel.filteredTeams.isEmpty {
                    ContentUnavailableView.search(text: viewModel.searchText)
                } else {
                    List {
                        ForEach(viewModel.groupedTeams, id: \.letter) { section in
                            Section(section.letter) {
                                ForEach(section.teams) { team in
                                    NavigationLink {
                                        TeamScheduleView(team: team)
                                    } label: {
                                        TeamRowView(team: team, season: seasonStore.selected)
                                    }
                                }
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("Teams")
            .searchable(text: $viewModel.searchText, prompt: "School or city")
            .refreshable {
                await viewModel.load(forceRefresh: true)
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    SeasonPicker()
                }
                if !viewModel.teams.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(seasonStore.selected.label)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            Text("\(viewModel.filteredTeams.count) schools")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .task {
                await viewModel.load()
            }
        }
    }
}

struct TeamRowView: View {
    let team: SchoolTeam
    let season: FootballSeason

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(team.name)
                    .font(.body.weight(.medium))
                    .foregroundStyle(.primary)
                Text("\(team.city) · \(season.shortLabel) schedule")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
    }
}