import Foundation

struct TeamScheduleGame: Identifiable, Hashable, Sendable {
    let id: String
    let date: Date
    let opponentName: String
    let homeAway: HomeAway
    let teamScore: Int?
    let opponentScore: Int?
    let result: String?
    let status: ContestState
    let detail: String

    enum HomeAway: String, Sendable {
        case home
        case away
        case neutral
        case unknown

        var label: String {
            switch self {
            case .home: return "Home"
            case .away: return "Away"
            case .neutral: return "Neutral"
            case .unknown: return ""
            }
        }
    }

    var scoreLine: String {
        guard let teamScore, let opponentScore else { return "—" }
        return "\(teamScore)-\(opponentScore)"
    }
}