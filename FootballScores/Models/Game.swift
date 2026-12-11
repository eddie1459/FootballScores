import Foundation

enum ContestState: String, Sendable {
    case pregame
    case inProgress
    case boxscore
    case scoreNotReported
    case unknown

    init(htmlValue: String) {
        switch htmlValue.lowercased() {
        case "pregame": self = .pregame
        case "contestinprogress", "live": self = .inProgress
        case "boxscore": self = .boxscore
        case "scorenotreported": self = .scoreNotReported
        default: self = .unknown
        }
    }

    var label: String {
        switch self {
        case .pregame: return "Scheduled"
        case .inProgress: return "Live"
        case .boxscore: return "Final"
        case .scoreNotReported: return "No score"
        case .unknown: return "—"
        }
    }
}

struct TeamScore: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let rank: Int?
    let score: Int?
    let isWinner: Bool

    var displayName: String {
        if let rank {
            return "(#\(rank)) \(name)"
        }
        return name
    }
}

enum CrowdScoreState: String, Hashable, Sendable {
    case none
    case pending
    case accepted
    case conflict
}

struct CrowdScoreInfo: Hashable, Sendable {
    let state: CrowdScoreState
    let awayScore: Int?
    let homeScore: Int?
    let submissionCount: Int
    let agreementCount: Int
}

struct FootballGame: Identifiable, Hashable, Sendable {
    let id: String
    let away: TeamScore
    let home: TeamScore
    let status: ContestState
    let detail: String
    let gameURL: URL?
    let isCrowdSourced: Bool
    let crowd: CrowdScoreInfo?

    init(
        id: String,
        away: TeamScore,
        home: TeamScore,
        status: ContestState,
        detail: String,
        gameURL: URL?,
        isCrowdSourced: Bool = false,
        crowd: CrowdScoreInfo? = nil
    ) {
        self.id = id
        self.away = away
        self.home = home
        self.status = status
        self.detail = detail
        self.gameURL = gameURL
        self.isCrowdSourced = isCrowdSourced
        self.crowd = crowd
    }

    var hasScore: Bool {
        away.score != nil && home.score != nil
    }

    var allowsCrowdEntry: Bool {
        switch status {
        case .pregame, .inProgress, .scoreNotReported, .unknown:
            return true
        case .boxscore:
            return !hasScore
        }
    }

    func contestId(strippingSeasonPrefix seasonID: String) -> String? {
        let prefix = "\(seasonID)-"
        guard id.hasPrefix(prefix) else { return nil }
        let raw = String(id.dropFirst(prefix.count))
        return raw.isEmpty ? nil : raw
    }

    func scoped(to seasonID: String) -> FootballGame {
        FootballGame(
            id: "\(seasonID)-\(id)",
            away: away,
            home: home,
            status: status,
            detail: detail,
            gameURL: gameURL,
            isCrowdSourced: isCrowdSourced,
            crowd: crowd
        )
    }
}

struct ScoreboardDay: Sendable {
    let date: Date
    let games: [FootballGame]
    let gameCount: Int
}