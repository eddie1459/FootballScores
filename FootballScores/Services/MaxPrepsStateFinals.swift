import Foundation

enum MaxPrepsStateFinals {
    static let playoffsHubURL = URL(string: "https://www.maxpreps.com/ky/football/playoffs/")!

    /// MaxPreps tournament list pages for seasons absent from the playoffs hub JSON.
    private static let fallbackListPages: [Int: URL] = [
        2021: URL(string: "https://www.maxpreps.com/tournament/list/4XA7gztlEeyA2wJt_kT-Ug/football-fall-21/2021-kentucky-high-school-football-playoff-brackets--khsaa-.htm")!,
        2022: URL(string: "https://www.maxpreps.com/tournament/list/psnIaNhtEeyA0wqb9tl3hA/football-22/2022-kentucky-high-school-football-playoff-brackets-khsaa.htm")!,
        2023: URL(string: "https://www.maxpreps.com/tournament/list/vEzQjgPGEe6A0wqb9tl3hA/football-23/2023-kentucky-high-school-football-playoff-brackets-khsaa.htm")!,
        2024: URL(string: "https://www.maxpreps.com/tournament/list/hb5KURL8Ee-A2Aqb9tl3hA/football-24/2024-kentucky-high-school-football-playoff-brackets-khsaa.htm")!,
        2025: URL(string: "https://www.maxpreps.com/tournament/list/_U1wCj1c6UmQtFZ8-KHCRQ/football-25/2025-kentucky-high-school-football-playoff-brackets-khsaa.htm")!,
    ]

    static func bracketURLs(for startYear: Int, playoffsHubHTML: String, listPageHTML: String? = nil) -> [Int: URL] {
        var urls = parseBracketLinks(in: playoffsHubHTML, startYear: startYear)
        if let listPageHTML {
            urls.merge(parseBracketLinks(in: listPageHTML, startYear: startYear)) { _, new in new }
        }
        return urls
    }

    static func fallbackListURL(for startYear: Int) -> URL? {
        fallbackListPages[startYear]
    }

    /// Keys are class sizes 1...6 (1A ... 6A).
    static func parseBracketLinks(in html: String, startYear: Int) -> [Int: URL] {
        let year = "\(startYear)"
        let patterns = [
            "https://www\\.maxpreps\\.com/tournament/[^\\s\"\\\\]+\(year)[^\\s\"\\\\]*class-(\\d)a\\.htm",
            "href=\"(/tournament/[^\\s\"\\\\]+\(year)[^\\s\"\\\\]*class-(\\d)a\\.htm)\"",
        ]

        var links: [Int: URL] = [:]
        for pattern in patterns {
            let resolved = pattern
            guard let regex = try? NSRegularExpression(pattern: resolved, options: [.caseInsensitive]) else { continue }
            let ns = html as NSString
            for match in regex.matches(in: html, range: NSRange(location: 0, length: ns.length)) {
                let classRange: NSRange
                let pathRange: NSRange
                if match.numberOfRanges >= 3, pattern.hasPrefix("href") {
                    pathRange = match.range(at: 1)
                    classRange = match.range(at: 2)
                } else if match.numberOfRanges >= 2 {
                    pathRange = match.range(at: 0)
                    classRange = match.range(at: 1)
                } else {
                    continue
                }
                guard let classNum = Int(ns.substring(with: classRange)), (1 ... 6).contains(classNum) else { continue }
                let path = ns.substring(with: pathRange)
                if path.hasPrefix("http") {
                    if let url = URL(string: path) { links[classNum] = url }
                } else if let url = URL(string: "https://www.maxpreps.com\(path)") {
                    links[classNum] = url
                }
            }
        }
        return links
    }

    static func parseStateFinal(html: String, classLabel: String) -> FootballGame? {
        guard let teamsBlock = extractChampionshipTeamsBlock(from: html) else { return nil }
        let teams = parseBracketTeams(from: teamsBlock)
        guard teams.count == 2 else { return nil }

        let urlString = teamsBlock.firstMatch(of: #"href="(https://www\.maxpreps\.com/ky/football/game/[^"]+)""#)
        let gameURL = urlString.flatMap { URL(string: $0) }
        let contestID = urlString.flatMap { $0.firstMatch(of: #"\?c=([a-f0-9-]+)"#) } ?? "\(classLabel)-state-final"

        let away = teams[0]
        let home = teams[1]
        let hasScores = away.score != nil && home.score != nil
        return FootballGame(
            id: contestID,
            away: away,
            home: home,
            status: hasScores ? .boxscore : .pregame,
            detail: classLabel,
            gameURL: gameURL
        )
    }

    static func parseFinalDate(from html: String, fallback: Date) -> Date {
        guard let iso = html.firstMatch(of: #"abbr class="start-date" title="(\d{4}-\d{2}-\d{2})"#) else {
            return fallback
        }
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "America/New_York")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.date(from: iso) ?? fallback
    }

    private static func extractChampionshipTeamsBlock(from html: String) -> String? {
        guard let championIndex = html.range(of: "championbox", options: .backwards) else { return nil }
        let afterChampion = html[championIndex.lowerBound...]
        guard let teamsStart = afterChampion.range(of: "<ul class=\"teams\"") else { return nil }
        let slice = afterChampion[teamsStart.lowerBound...]
        guard let teamsEnd = slice.range(of: "</ul>") else { return nil }
        return String(slice[..<teamsEnd.upperBound])
    }

    private static func parseBracketTeams(from teamsHTML: String) -> [TeamScore] {
        // Score link text is often spaced: `...result" >23</a>`.
        let pattern = #"<li class="team (matchwinner|matchloser)"[^>]*>.*?<span class="name"[^>]*>.*?>([^<]+)</a>.*?<a class="result"[^>]*>\s*(\d+)\s*</a>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators, .caseInsensitive]) else {
            return []
        }
        let ns = teamsHTML as NSString
        return regex.matches(in: teamsHTML, range: NSRange(location: 0, length: ns.length)).compactMap { match in
            guard match.numberOfRanges >= 4 else { return nil }
            let winner = ns.substring(with: match.range(at: 1)).lowercased().contains("winner")
            let name = ns.substring(with: match.range(at: 2)).trimmingCharacters(in: .whitespacesAndNewlines)
            let score = Int(ns.substring(with: match.range(at: 3)))
            let slug = name.lowercased().replacingOccurrences(of: #"[^a-z0-9]+"#, with: "-", options: .regularExpression)
            return TeamScore(id: slug, name: name, rank: nil, score: score, isWinner: winner)
        }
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