import Foundation

enum FootballScoresAPIError: LocalizedError {
    case badURL
    case badResponse(Int)
    case decodingFailed
    case unavailable

    var errorDescription: String? {
        switch self {
        case .badURL:
            return "Could not reach the scores API."
        case .unavailable:
            return "The scores API did not respond. Is Docker running?"
        case .decodingFailed:
            return "The scores API returned unexpected data. Try restarting the API container."
        case let .badResponse(code):
            switch code {
            case 404:
                return "Crowd scoring is not available on this API (restart with: docker compose restart api)."
            case 422:
                return "This score could not be accepted. Check the values and try again."
            default:
                return "The scores API returned an error (HTTP \(code))."
            }
        }
    }
}

enum APIGameDaySearchDirection: String {
    case nearest
    case previous
    case next
}

private enum FootballScoresAPIDateDecoder: Sendable {
    static func decode(from decoder: Decoder) throws -> Date {
        let container = try decoder.singleValueContainer()
        let value = try container.decode(String.self)

        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = iso.date(from: value) { return date }

        iso.formatOptions = [.withInternetDateTime]
        if let date = iso.date(from: value) { return date }

        let eastern = TimeZone(identifier: "America/New_York") ?? .current
        for format in ["yyyy-MM-dd'T'HH:mm:ss.SSS", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd"] {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = eastern
            formatter.dateFormat = format
            if let date = formatter.date(from: value) { return date }
        }
        throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unrecognized date: \(value)")
    }
}

actor FootballScoresAPIClient {
    static let shared = FootballScoresAPIClient()

    private let session: URLSession
    private let decoder: JSONDecoder
    private let easternCalendar: Calendar

    init(session: URLSession = .shared) {
        self.session = session
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { @Sendable decoder in
            try FootballScoresAPIDateDecoder.decode(from: decoder)
        }
        self.decoder = decoder

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York") ?? .current
        self.easternCalendar = calendar
    }

    func fetchTeams() async throws -> [SchoolTeam] {
        let payload: [APITeam] = try await get(path: "/v1/teams")
        return payload.map(\.model)
    }

    func fetchScoreboard(season: FootballSeason, on day: Date) async throws -> ScoreboardDay {
        let dayString = Self.apiDayFormatter.string(from: day)
        var components = URLComponents(
            url: APIConfiguration.baseURL.appendingPathComponent("/v1/scoreboard"),
            resolvingAgainstBaseURL: false
        )
        components?.queryItems = [
            URLQueryItem(name: "season", value: season.slug),
            URLQueryItem(name: "date", value: dayString),
        ]
        guard let url = components?.url else { throw FootballScoresAPIError.badURL }

        let payload: APIScoreboard = try await get(url: url)
        let games = payload.games.map { $0.model(scopedTo: season.id) }
        let boardDate = payload.date ?? easternCalendar.startOfDay(for: day)
        return ScoreboardDay(date: boardDate, games: games, gameCount: payload.gameCount ?? games.count)
    }

    func fetchSchedule(team: SchoolTeam, season: FootballSeason) async throws -> [TeamScheduleGame] {
        var components = URLComponents(
            url: APIConfiguration.baseURL.appendingPathComponent("/v1/schedule"),
            resolvingAgainstBaseURL: false
        )
        components?.queryItems = [
            URLQueryItem(name: "school_id", value: team.id),
            URLQueryItem(name: "season", value: season.slug),
        ]
        guard let url = components?.url else { throw FootballScoresAPIError.badURL }

        let payload: [APIScheduleGame] = try await get(url: url)
        return payload.map(\.model)
    }

    func seasonExistsInDatabase(_ season: FootballSeason) async -> Bool {
        do {
            let seasons: [APISeason] = try await get(path: "/v1/seasons")
            return seasons.contains { $0.slug == season.slug && ($0.gameCount ?? 0) > 0 }
        } catch {
            return false
        }
    }

    func submitCrowdScore(
        contestId: String,
        reporterId: String,
        awayScore: Int,
        homeScore: Int
    ) async throws -> CrowdScoreSubmissionResult {
        guard let url = URL(string: "/v1/crowd-scores", relativeTo: APIConfiguration.baseURL)?.absoluteURL else {
            throw FootballScoresAPIError.badURL
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = [
            "contestId": contestId,
            "reporterId": reporterId,
            "awayScore": awayScore,
            "homeScore": homeScore,
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw FootballScoresAPIError.unavailable
        }
        guard (200 ... 299).contains(http.statusCode) else {
            throw FootballScoresAPIError.badResponse(http.statusCode)
        }
        do {
            let payload = try decoder.decode(APICrowdScoreResponse.self, from: data)
            return CrowdScoreSubmissionResult(
                contestId: payload.contestId,
                crowd: payload.crowd.model,
                isCrowdSourced: payload.isCrowdSourced
            )
        } catch {
            throw FootballScoresAPIError.decodingFailed
        }
    }

    func fetchGameDay(
        season: FootballSeason,
        near day: Date,
        direction: APIGameDaySearchDirection
    ) async throws -> Date {
        let dayString = Self.apiDayFormatter.string(from: day)
        var components = URLComponents(
            url: APIConfiguration.baseURL.appendingPathComponent("/v1/game-day"),
            resolvingAgainstBaseURL: false
        )
        components?.queryItems = [
            URLQueryItem(name: "season", value: season.slug),
            URLQueryItem(name: "date", value: dayString),
            URLQueryItem(name: "direction", value: direction.rawValue),
        ]
        guard let url = components?.url else { throw FootballScoresAPIError.badURL }

        let payload: APIGameDay = try await get(url: url)
        return payload.date ?? easternCalendar.startOfDay(for: day)
    }

    // MARK: - HTTP

    private func get<T: Decodable>(path: String) async throws -> T {
        let url = APIConfiguration.baseURL.appendingPathComponent(path)
        return try await get(url: url)
    }

    private func get<T: Decodable>(url: URL) async throws -> T {
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw FootballScoresAPIError.unavailable
        }
        guard (200 ... 299).contains(http.statusCode) else {
            throw FootballScoresAPIError.badResponse(http.statusCode)
        }
        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            throw FootballScoresAPIError.decodingFailed
        }
    }

    private static let apiDayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "America/New_York")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

}

// MARK: - DTOs

private struct APISeason: Decodable {
    let slug: String
    let gameCount: Int?
}

private struct APIGameDay: Decodable {
    let date: Date?
    let gameCount: Int?
}

private struct APITeam: Decodable {
    let id: String
    let name: String
    let city: String
    let maxPrepsPath: String

    var model: SchoolTeam {
        SchoolTeam(id: id, name: name, city: city, maxPrepsPath: maxPrepsPath)
    }
}

private struct APIScoreboard: Decodable {
    let date: Date?
    let gameCount: Int?
    let games: [APIGame]
}

private struct APIGame: Decodable {
    let id: String
    let away: APITeamScore
    let home: APITeamScore
    let status: String
    let detail: String
    let gameURL: URL?
    let isCrowdSourced: Bool?
    let crowd: APICrowdScore?

    func model(scopedTo seasonID: String) -> FootballGame {
        FootballGame(
            id: id,
            away: away.model,
            home: home.model,
            status: ContestState(apiValue: status),
            detail: detail,
            gameURL: gameURL,
            isCrowdSourced: isCrowdSourced ?? false,
            crowd: crowd?.model
        ).scoped(to: seasonID)
    }
}

struct CrowdScoreSubmissionResult: Sendable {
    let contestId: String
    let crowd: CrowdScoreInfo
    let isCrowdSourced: Bool
}

private struct APICrowdScoreResponse: Decodable {
    let contestId: String
    let crowd: APICrowdScore
    let isCrowdSourced: Bool
}

private struct APICrowdScore: Decodable {
    let state: String
    let awayScore: Int?
    let homeScore: Int?
    let submissionCount: Int
    let agreementCount: Int

    var model: CrowdScoreInfo {
        CrowdScoreInfo(
            state: CrowdScoreState(apiValue: state),
            awayScore: awayScore,
            homeScore: homeScore,
            submissionCount: submissionCount,
            agreementCount: agreementCount
        )
    }
}

private extension CrowdScoreState {
    init(apiValue: String) {
        self = CrowdScoreState(rawValue: apiValue) ?? .none
    }
}

private struct APITeamScore: Decodable {
    let id: String
    let name: String
    let rank: Int?
    let score: Int?
    let isWinner: Bool

    var model: TeamScore {
        TeamScore(id: id, name: name, rank: rank, score: score, isWinner: isWinner)
    }
}

private struct APIScheduleGame: Decodable {
    let id: String
    let date: Date
    let opponentName: String
    let homeAway: String
    let teamScore: Int?
    let opponentScore: Int?
    let result: String?
    let status: String
    let detail: String

    var model: TeamScheduleGame {
        TeamScheduleGame(
            id: id,
            date: date,
            opponentName: opponentName,
            homeAway: TeamScheduleGame.HomeAway(apiValue: homeAway),
            teamScore: teamScore,
            opponentScore: opponentScore,
            result: result,
            status: ContestState(apiValue: status),
            detail: detail
        )
    }
}

private extension ContestState {
    init(apiValue: String) {
        switch apiValue.lowercased() {
        case "pregame": self = .pregame
        case "in_progress": self = .inProgress
        case "boxscore": self = .boxscore
        case "score_not_reported": self = .scoreNotReported
        default: self = .unknown
        }
    }
}

private extension TeamScheduleGame.HomeAway {
    init(apiValue: String) {
        switch apiValue.lowercased() {
        case "home": self = .home
        case "away": self = .away
        case "neutral": self = .neutral
        default: self = .unknown
        }
    }
}