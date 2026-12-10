import Foundation

@MainActor
final class TeamsViewModel: ObservableObject {
    @Published private(set) var teams: [SchoolTeam] = []
    @Published private(set) var isLoading = true
    @Published var searchText = ""
    @Published var errorMessage: String?

    private let service: TeamsService

    init(service: TeamsService = .shared) {
        self.service = service
    }

    var filteredTeams: [SchoolTeam] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return teams }
        return teams.filter {
            $0.name.localizedCaseInsensitiveContains(query)
                || $0.city.localizedCaseInsensitiveContains(query)
        }
    }

    var groupedTeams: [(letter: String, teams: [SchoolTeam])] {
        Dictionary(grouping: filteredTeams) { team in
            String(team.name.prefix(1)).uppercased()
        }
        .map { (letter: $0.key, teams: $0.value) }
        .sorted { $0.letter < $1.letter }
    }

    func load(forceRefresh: Bool = false) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            teams = try await service.fetchTeams(forceRefresh: forceRefresh)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}