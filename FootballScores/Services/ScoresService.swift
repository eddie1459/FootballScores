import Foundation

enum ScoresServiceError: LocalizedError {
    case badURL
    case badResponse
    case emptyBody
    case bracketsUnavailable(seasonLabel: String)

    var errorDescription: String? {
        switch self {
        case .badURL: return "Could not build the scores URL."
        case .badResponse: return "MaxPreps returned an unexpected response."
        case .emptyBody: return "No scoreboard data was returned."
        case let .bracketsUnavailable(seasonLabel):
            return "MaxPreps doesn’t list KHSAA state championship brackets for \(seasonLabel) yet. Try 2021–2025."
        }
    }
}

actor ScoresService {
    static let shared = ScoresService()

    private let session: URLSession
    private var cachedPlayoffsHubHTML: String?

    init(session: URLSession = .shared) {
        self.session = session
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