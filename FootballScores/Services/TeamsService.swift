import Foundation

actor TeamsService {
    static let shared = TeamsService()

    private let session: URLSession
    private static let schoolsURL = URL(string: "https://www.maxpreps.com/ky/football/schools/")!
    private var cached: [SchoolTeam]?

    init(session: URLSession = .shared) {
        self.session = session
    }

    func fetchTeams(forceRefresh: Bool = false) async throws -> [SchoolTeam] {
        if let cached, !forceRefresh { return cached }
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