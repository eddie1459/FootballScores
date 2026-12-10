import Foundation

struct SchoolTeam: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let city: String
    /// e.g. `/ky/louisville/trinity-shamrocks/football/`
    let maxPrepsPath: String

    var sortKey: String { name }

    func seasonProfileURL(for season: FootballSeason) -> URL? {
        URL(string: "https://www.maxpreps.com\(maxPrepsPath)\(season.slug)/")
    }

    func seasonScheduleURL(for season: FootballSeason) -> URL? {
        URL(string: "https://www.maxpreps.com\(maxPrepsPath)\(season.slug)/schedule/")
    }
}