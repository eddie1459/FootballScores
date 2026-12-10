import Foundation

struct FootballSeason: Identifiable, Hashable, Sendable {
    /// MaxPreps slug, e.g. `25-26`
    let slug: String
    /// Calendar year when the season starts (fall kickoff).
    let startYear: Int

    var id: String { slug }

    var label: String {
        let end = startYear + 1
        return "\(startYear)-\(String(end % 100).padStart(2, with: "0"))"
    }

    var shortLabel: String {
        let start = startYear % 100
        let end = (startYear + 1) % 100
        return String(format: "%02d-%02d", start, end)
    }

    /// Builds the ten most recent KY football seasons (current first).
    static func recent(count: Int = 10, referenceDate: Date = Date(), calendar: Calendar = .current) -> [FootballSeason] {
        let currentStart = footballSeasonStartYear(for: referenceDate, calendar: calendar)
        return (0 ..< count).map { offset in
            let year = currentStart - offset
            let startYY = year % 100
            let endYY = (year + 1) % 100
            return FootballSeason(slug: String(format: "%02d-%02d", startYY, endYY), startYear: year)
        }
    }

    /// July–December uses that calendar year's season; Jan–June uses the prior year's season.
    static func footballSeasonStartYear(for date: Date, calendar: Calendar) -> Int {
        let year = calendar.component(.year, from: date)
        let month = calendar.component(.month, from: date)
        return month >= 7 ? year : year - 1
    }

}

private extension String {
    func padStart(_ length: Int, with character: Character) -> String {
        if count >= length { return self }
        return String(repeating: character, count: length - count) + self
    }
}