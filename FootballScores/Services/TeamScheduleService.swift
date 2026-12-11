import Foundation

actor TeamScheduleService {
    static let shared = TeamScheduleService()

    private let session: URLSession
    private let api: FootballScoresAPIClient
    private var cache: [String: [TeamScheduleGame]] = [:]

    init(session: URLSession = .shared, api: FootballScoresAPIClient = .shared) {
        self.session = session
        self.api = api
    }

    private func cacheKey(team: SchoolTeam, season: FootballSeason) -> String {
        "\(team.id)-\(season.slug)"
    }

    func fetchSchedule(team: SchoolTeam, season: FootballSeason, forceRefresh: Bool = false) async throws -> [TeamScheduleGame] {
        let key = cacheKey(team: team, season: season)
        if let cached = cache[key], !forceRefresh { return cached }

        if APIConfiguration.isEnabled,
           await api.seasonExistsInDatabase(season) {
            do {
                let games = try await api.fetchSchedule(team: team, season: season)
                cache[key] = games
                return games
            } catch {
                // Fall through to MaxPreps when the API is down.
            }
        }

        guard let url = team.seasonScheduleURL(for: season) else {
            throw ScoresServiceError.badURL
        }

        let (data, response) = try await session.data(for: MaxPrepsHTTP.desktopRequest(url: url))
        guard let http = response as? HTTPURLResponse, (200 ... 299).contains(http.statusCode) else {
            throw ScoresServiceError.badResponse
        }
        guard let html = String(data: data, encoding: .utf8), !html.isEmpty else {
            throw ScoresServiceError.emptyBody
        }

        let games = MaxPrepsScheduleParser.parse(html: html)
        cache[key] = games
        return games
    }
}