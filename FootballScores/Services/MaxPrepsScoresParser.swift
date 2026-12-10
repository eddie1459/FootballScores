import Foundation

enum MaxPrepsScoresParser {
    /// Desktop scoreboard uses `ContentBottom_…`; mobile uses `content_ContestsPanel`.
    private static let panelMarkers = [
        "ctl00_ContentBottom_ContestsPanel",
        "ctl00_content_ContestsPanel",
    ]

    static func parse(html: String, fallbackDate: Date) -> ScoreboardDay {
        guard let panel = extractContestsPanel(from: html) else {
            return ScoreboardDay(date: fallbackDate, games: [], gameCount: 0)
        }
        let games = parseGames(from: panel)
        let count = parseGameCount(from: panel) ?? games.count
        let date = parseSummaryDate(from: panel) ?? fallbackDate
        return ScoreboardDay(date: date, games: games, gameCount: count)
    }

    private static func extractContestsPanel(from html: String) -> String? {
        for marker in panelMarkers {
            guard let start = html.range(of: marker) else { continue }
            let slice = html[start.lowerBound...]
            if let contestsEnd = slice.range(of: "</div>\n\t\t</div>\n\n\t\t\t<div id=\"ctl00_content_Xcellent25ContestsPanel\"") {
                return String(slice[..<contestsEnd.lowerBound])
            }
            if let contestsEnd = slice.range(of: "<div id=\"ctl00_content_Xcellent25ContestsPanel\"") {
                return String(slice[..<contestsEnd.lowerBound])
            }
            if let end = slice.range(of: "<div class=\"related-scoreboards\">") {
                return String(slice[..<end.lowerBound])
            }
            return String(slice)
        }
        return nil
    }

    private static func parseGameCount(from panel: String) -> Int? {
        if let match = panel.firstMatch(of: #"<span class="contest-count"\s*>(\d+)\s*Games"#) {
            return Int(match)
        }
        if let match = panel.firstMatch(of: #"<span class="contest-count"\s*>(\d+)\s*Game"#) {
            return Int(match)
        }
        return nil
    }

    private static func parseSummaryDate(from panel: String) -> Date? {
        guard let iso = panel.firstMatch(of: #"<time datetime="([^"]+)""#) else { return nil }
        return ISO8601DateFormatter().date(from: iso)
    }

    private static func parseGames(from panel: String) -> [FootballGame] {
        let chunks = panel.components(separatedBy: "<li class=\"c\"")
        var games: [FootballGame] = []
        games.reserveCapacity(chunks.count)

        for chunk in chunks {
            guard let contestID = chunk.firstMatch(of: #"data-contest-id="([a-f0-9-]+)""#) else { continue }
            if chunk.contains("data-contest-state=\"placeholder\"") { continue }
            if let game = parseGameBlock(contestID: contestID, block: chunk) {
                games.append(game)
            }
        }
        return games
    }

    private static func parseGameBlock(contestID: String, block: String) -> FootballGame? {
        let stateRaw = block.firstMatch(of: #"data-contest-state="([^"]+)""#) ?? "unknown"
        let state = ContestState(htmlValue: stateRaw)
        let detail = block.firstMatch(of: #"<div class="details"\s*>([^<]*)"#)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? state.label
        let urlString = block.firstMatch(of: #"href="(https://www\.maxpreps\.com/[^"]+)""#)
        let gameURL = urlString.flatMap { URL(string: $0) }

        let teamPattern = #"<li[^>]*data-result="(\d)"[^>]*>(.*?)</li>"#
        guard let teamRegex = try? NSRegularExpression(pattern: teamPattern, options: [.dotMatchesLineSeparators]) else {
            return nil
        }
        let nsBlock = block as NSString
        let teamMatches = teamRegex.matches(in: block, range: NSRange(location: 0, length: nsBlock.length))
        guard teamMatches.count == 2 else { return nil }

        let teams = teamMatches.compactMap { match -> TeamScore? in
            guard match.numberOfRanges >= 3 else { return nil }
            let openingTag = nsBlock.substring(with: match.range(at: 0))
            let teamBlock = nsBlock.substring(with: match.range(at: 2))
            let isWinner = openingTag.contains("winner")
            return parseTeam(block: teamBlock, isWinner: isWinner)
        }
        guard teams.count == 2 else { return nil }

        // MaxPreps lists away team first when @ is in summary; row order is display order (away, home).
        return FootballGame(
            id: contestID,
            away: teams[0],
            home: teams[1],
            status: state,
            detail: detail.isEmpty ? state.label : detail,
            gameURL: gameURL
        )
    }

    private static func parseTeam(block: String, isWinner: Bool) -> TeamScore? {
        let nameHTML = block.firstMatch(of: #"<div class="name"\s*>(.*?)</div>"#) ?? ""
        let rank = nameHTML.firstMatch(of: #"<span class="rank"\s*>\(#(\d+)\)</span>"#).flatMap { Int($0) }
        var name = nameHTML
            .replacingOccurrences(of: #"<span class="rank"[^>]*>\([^)]*\)</span>"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty { return nil }

        let score = block.firstMatch(of: #"<div class="score"\s*>(\d+)</div>"#).flatMap { Int($0) }
        let slug = name.lowercased().replacingOccurrences(of: #"[^a-z0-9]+"#, with: "-", options: .regularExpression)

        return TeamScore(
            id: slug,
            name: name,
            rank: rank,
            score: score,
            isWinner: isWinner
        )
    }
}

private extension String {
    func firstMatch(of pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators, .caseInsensitive]) else {
            return nil
        }
        let ns = self as NSString
        guard let match = regex.firstMatch(in: self, range: NSRange(location: 0, length: ns.length)),
              match.numberOfRanges >= 2 else { return nil }
        return ns.substring(with: match.range(at: 1))
    }
}