import Foundation

enum GameDaySearchDirection {
    case nearest
    case previous
    case next
}

enum ScoresServiceError: LocalizedError {
    case badURL
    case badResponse
    case emptyBody
    case bracketsUnavailable(seasonLabel: String)
    case seasonNotInDatabase(seasonLabel: String)

    var errorDescription: String? {
        switch self {
        case .badURL: return "Could not build the scores URL."
        case .badResponse: return "MaxPreps returned an unexpected response."
        case .emptyBody: return "No scoreboard data was returned."
        case let .bracketsUnavailable(seasonLabel):
            return "MaxPreps doesn’t list KHSAA state championship brackets for \(seasonLabel) yet. Try 2021–2025."
        case let .seasonNotInDatabase(seasonLabel):
            return "No \(seasonLabel) games in the local database. Run the backfill script or pick another season."
        }
    }
}

actor ScoresService {
    static let shared = ScoresService()

    private let session: URLSession
    private let api: FootballScoresAPIClient
    private var cachedPlayoffsHubHTML: String?

    init(session: URLSession = .shared, api: FootballScoresAPIClient = .shared) {
        self.session = session
        self.api = api
    }

    func fetchScoreboard(for season: FootballSeason, on date: Date) async throws -> ScoreboardDay {
        let calendar = FootballSeason.easternCalendar
        let day = season.clampedScoreboardDate(date, calendar: calendar)

        if APIConfiguration.isEnabled,
           await api.seasonExistsInDatabase(season) {
            do {
                return try await api.fetchScoreboard(season: season, on: day)
            } catch FootballScoresAPIError.badResponse(404) {
                throw ScoresServiceError.seasonNotInDatabase(seasonLabel: season.label)
            } catch {
                // Fall through to MaxPreps when the API is down.
            }
        }

        return try await fetchScoreboardFromMaxPreps(season: season, on: day)
    }

    func seasonHasDatabaseGames(_ season: FootballSeason) async -> Bool {
        guard APIConfiguration.isEnabled else { return false }
        return await api.seasonExistsInDatabase(season)
    }

    func findGameDay(
        for season: FootballSeason,
        near date: Date,
        direction: GameDaySearchDirection
    ) async -> Date? {
        guard APIConfiguration.isEnabled,
              await api.seasonExistsInDatabase(season) else { return nil }
        let calendar = FootballSeason.easternCalendar
        let day = season.clampedScoreboardDate(date, calendar: calendar)
        let apiDirection: APIGameDaySearchDirection
        switch direction {
        case .nearest: apiDirection = .nearest
        case .previous: apiDirection = .previous
        case .next: apiDirection = .next
        }
        do {
            return try await api.fetchGameDay(season: season, near: day, direction: apiDirection)
        } catch FootballScoresAPIError.badResponse(404) {
            return nil
        } catch {
            return nil
        }
    }

    func fetchStateChampionships(for season: FootballSeason) async throws -> ScoreboardDay {
        let hubHTML = try await fetchPlayoffsHubHTML()
        var bracketURLs = MaxPrepsStateFinals.bracketURLs(for: season.startYear, playoffsHubHTML: hubHTML)

        if bracketURLs.count < 6, let listURL = MaxPrepsStateFinals.fallbackListURL(for: season.startYear) {
            let listHTML = try await fetchHTML(from: listURL)
            bracketURLs.merge(
                MaxPrepsStateFinals.parseBracketLinks(in: listHTML, startYear: season.startYear)
            ) { _, new in new }
        }

        guard !bracketURLs.isEmpty else {
            throw ScoresServiceError.bracketsUnavailable(seasonLabel: season.label)
        }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York") ?? .current
        let fallbackFinalDate = calendar.date(from: DateComponents(year: season.startYear, month: 12, day: 1)) ?? Date()

        var games: [FootballGame] = []
        games.reserveCapacity(6)
        var latestDate = fallbackFinalDate

        for classSize in (1 ... 6).reversed() {
            guard let bracketURL = bracketURLs[classSize] else { continue }
            let html = try await fetchHTML(from: bracketURL)
            let label = "Class \(classSize)A"
            if let parsed = MaxPrepsStateFinals.parseStateFinal(html: html, classLabel: label) {
                games.append(parsed.scoped(to: season.id))
            }
            latestDate = MaxPrepsStateFinals.parseFinalDate(from: html, fallback: latestDate)
        }

        return ScoreboardDay(date: latestDate, games: games, gameCount: games.count)
    }

    private func fetchScoreboardFromMaxPreps(season: FootballSeason, on date: Date) async throws -> ScoreboardDay {
        guard let url = maxPrepsScoreboardURL(for: date) else {
            throw ScoresServiceError.badURL
        }
        let html = try await fetchHTML(from: url)
        let board = MaxPrepsScoresParser.parse(html: html, fallbackDate: date)
        let games = board.games.map { $0.scoped(to: season.id) }
        return ScoreboardDay(date: board.date, games: games, gameCount: board.gameCount)
    }

    private func maxPrepsScoreboardURL(for date: Date) -> URL? {
        let calendar = FootballSeason.easternCalendar
        let month = calendar.component(.month, from: date)
        let day = calendar.component(.day, from: date)
        let year = calendar.component(.year, from: date)
        return URL(string: "https://www.maxpreps.com/ky/football/scores/?date=\(month)/\(day)/\(year)")
    }

    private func fetchPlayoffsHubHTML() async throws -> String {
        if let cachedPlayoffsHubHTML { return cachedPlayoffsHubHTML }
        let html = try await fetchHTML(from: MaxPrepsStateFinals.playoffsHubURL)
        cachedPlayoffsHubHTML = html
        return html
    }

    private func fetchHTML(from url: URL) async throws -> String {
        let (data, response) = try await session.data(for: MaxPrepsHTTP.desktopRequest(url: url))
        guard let http = response as? HTTPURLResponse, (200 ... 299).contains(http.statusCode) else {
            throw ScoresServiceError.badResponse
        }
        guard let html = String(data: data, encoding: .utf8), !html.isEmpty else {
            throw ScoresServiceError.emptyBody
        }
        return html
    }
}