import Foundation

enum ScoresServiceError: LocalizedError {
    case badURL
    case badResponse
    case emptyBody

    var errorDescription: String? {
        switch self {
        case .badURL: return "Could not build the scores URL."
        case .badResponse: return "MaxPreps returned an unexpected response."
        case .emptyBody: return "No scoreboard data was returned."
        }
    }
}

actor ScoresService {
    static let shared = ScoresService()

    private let session: URLSession
    private static let kyScoresBase = URL(string: "https://www.maxpreps.com/ky/football/scores/")!

    init(session: URLSession = .shared) {
        self.session = session
    }

    func fetchScoreboard(for date: Date) async throws -> ScoreboardDay {
        let url = try makeScoresURL(for: date)
        var request = URLRequest(url: url)
        // Desktop layout includes the full dated KY scoreboard HTML the parser expects.
        request.setValue(
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15",
            forHTTPHeaderField: "User-Agent"
        )
        request.cachePolicy = .reloadIgnoringLocalCacheData

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200 ... 299).contains(http.statusCode) else {
            throw ScoresServiceError.badResponse
        }
        guard let html = String(data: data, encoding: .utf8), !html.isEmpty else {
            throw ScoresServiceError.emptyBody
        }
        return MaxPrepsScoresParser.parse(html: html, fallbackDate: date)
    }

    private func makeScoresURL(for date: Date) throws -> URL {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York") ?? .current
        let components = calendar.dateComponents([.month, .day, .year], from: date)
        guard let month = components.month, let day = components.day, let year = components.year else {
            throw ScoresServiceError.badURL
        }
        var url = Self.kyScoresBase
        url.append(queryItems: [
            URLQueryItem(name: "date", value: "\(month)/\(day)/\(year)"),
        ])
        return url
    }
}