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

struct FootballGame: Identifiable, Hashable, Sendable {
    let id: String
    let away: TeamScore
    let home: TeamScore
    let status: ContestState
    let detail: String
    let gameURL: URL?

    var hasScore: Bool {
        away.score != nil && home.score != nil
    }

    func scoped(to seasonID: String) -> FootballGame {
        FootballGame(
            id: "\(seasonID)-\(id)",
            away: away,
            home: home,
            status: status,
            detail: detail,
            gameURL: gameURL
        )
    }
}

struct ScoreboardDay: Sendable {
    let date: Date
    let games: [FootballGame]
    let gameCount: Int
}