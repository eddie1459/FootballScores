import Foundation

enum MaxPrepsScheduleParser {
    private enum ContestIndex {
        static let contestId = 1
        static let hasResult = 4
        static let details = 6
        static let date = 11
        static let contestState = 16
        static let currentTeam = 37
        static let opponentTeam = 38
    }

    private enum TeamIndex {
        static let result = 5
        static let score = 6
        static let homeAwayType = 11
        static let formattedName = 19
    }

    static func parse(html: String) -> [TeamScheduleGame] {
        guard let rows = MaxPrepsRSCJSON.contests(from: html) else { return [] }

        let games = rows.compactMap { decodeGame($0) }
        return games.sorted { $0.date < $1.date }
    }

    private static func decodeGame(_ value: Any) -> TeamScheduleGame? {
        guard let row = value as? [Any] else { return nil }

        guard
            let contestID = row[safe: ContestIndex.contestId] as? String,
            let dateString = row[safe: ContestIndex.date] as? String,
            let date = parseDate(dateString)
        else { return nil }

        let currentTuple = row[safe: ContestIndex.currentTeam] as? [Any]
        let opponentTuple = row[safe: ContestIndex.opponentTeam] as? [Any]
        guard let currentTuple, let opponentTuple else { return nil }

        let hasResult = row[safe: ContestIndex.hasResult] as? Bool ?? false
        let stateRaw = row[safe: ContestIndex.contestState]
        let status = mapContestState(stateRaw, hasResult: hasResult)

        var detail = (row[safe: ContestIndex.details] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if detail.isEmpty {
            detail = hasResult ? status.label : (status == .pregame ? "Scheduled" : status.label)
        }

        return TeamScheduleGame(
            id: contestID,
            date: date,
            opponentName: stringValue(opponentTuple[safe: TeamIndex.formattedName]) ?? "TBA",
            homeAway: mapHomeAway(currentTuple[safe: TeamIndex.homeAwayType]),
            teamScore: intValue(currentTuple[safe: TeamIndex.score]),
            opponentScore: intValue(opponentTuple[safe: TeamIndex.score]),
            result: stringValue(currentTuple[safe: TeamIndex.result]),
            status: status,
            detail: detail
        )
    }

    private static func parseDate(_ value: String) -> Date? {
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = iso.date(from: value) { return date }
        iso.formatOptions = [.withInternetDateTime]
        if let date = iso.date(from: value) { return date }

        // MaxPreps often omits a timezone (e.g. `2024-08-09T18:00:00`); treat as Eastern.
        for format in ["yyyy-MM-dd'T'HH:mm:ss.SSS", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd"] {
            easternFormatter.dateFormat = format
            if let date = easternFormatter.date(from: value) { return date }
        }
        return nil
    }

    private static let easternFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "America/New_York")
        return formatter
    }()

    private static func mapContestState(_ raw: Any?, hasResult: Bool) -> ContestState {
        let mapped: ContestState
        switch raw {
        case let number as Int:
            mapped = mapContestStateCode(number)
        case let number as Double:
            mapped = mapContestStateCode(Int(number))
        default:
            mapped = .unknown
        }
        if mapped == .unknown, hasResult { return .boxscore }
        return mapped
    }

    private static func mapContestStateCode(_ code: Int) -> ContestState {
        switch code {
        case 2: return .pregame
        case 3: return .inProgress
        case 4: return .boxscore
        case 5: return .scoreNotReported
        default: return .unknown
        }
    }

    private static func mapHomeAway(_ raw: Any?) -> TeamScheduleGame.HomeAway {
        let value: Int?
        if let int = raw as? Int { value = int }
        else if let double = raw as? Double { value = Int(double) }
        else { value = nil }
        switch value {
        case 0: return .home
        case 1: return .away
        case 2: return .neutral
        default: return .unknown
        }
    }

    private static func intValue(_ raw: Any?) -> Int? {
        if let value = raw as? Int { return value }
        if let value = raw as? Double { return Int(value) }
        if let value = raw as? String { return Int(value) }
        return nil
    }

    private static func stringValue(_ raw: Any?) -> String? {
        raw as? String
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        guard indices.contains(index) else { return nil }
        return self[index]
    }
}