import Foundation

actor TeamsService {
    static let shared = TeamsService()

    private let session: URLSession
    private let api: FootballScoresAPIClient
    private static let schoolsURL = URL(string: "https://www.maxpreps.com/ky/football/schools/")!
    private var cached: [SchoolTeam]?

    init(session: URLSession = .shared, api: FootballScoresAPIClient = .shared) {
        self.session = session
        self.api = api
    }

    func fetchTeams(forceRefresh: Bool = false) async throws -> [SchoolTeam] {
        if let cached, !forceRefresh { return cached }

        if APIConfiguration.isEnabled {
            do {
                let teams = try await api.fetchTeams()
                if !teams.isEmpty {
                    cached = teams
                    return teams
                }
            } catch {
                // Fall through to MaxPreps when the API is down or empty.
            }
        }

        let request = MaxPrepsHTTP.desktopRequest(url: Self.schoolsURL)
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200 ... 299).contains(http.statusCode) else {
            throw ScoresServiceError.badResponse
        }
        guard let html = String(data: data, encoding: .utf8), !html.isEmpty else {
            throw ScoresServiceError.emptyBody
        }
        let teams = MaxPrepsTeamsParser.parse(html: html)
        cached = teams
        return teams
    }
}