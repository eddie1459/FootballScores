import Foundation

@MainActor
final class TeamScheduleViewModel: ObservableObject {
    @Published private(set) var games: [TeamScheduleGame] = []
    @Published private(set) var isLoading = true
    @Published var errorMessage: String?

    private let service: TeamScheduleService

    init(service: TeamScheduleService = .shared) {
        self.service = service
    }

    func load(team: SchoolTeam, season: FootballSeason, forceRefresh: Bool = false) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            games = try await service.fetchSchedule(team: team, season: season, forceRefresh: forceRefresh)
            if games.isEmpty {
                errorMessage = "Schedule data could not be read. Pull to refresh or try another season."
            }
        } catch {
            errorMessage = error.localizedDescription
            games = []
        }
    }

    var record: String? {
        let wins = games.filter { $0.result == "W" }.count
        let losses = games.filter { $0.result == "L" }.count
        guard wins + losses > 0 else { return nil }
        return "\(wins)-\(losses)"
    }
}