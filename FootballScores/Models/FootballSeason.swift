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

    func contains(_ date: Date, calendar: Calendar) -> Bool {
        guard
            let start = calendar.date(from: DateComponents(year: startYear, month: 8, day: 1)),
            let end = calendar.date(from: DateComponents(year: startYear + 1, month: 2, day: 15))
        else { return false }
        let day = calendar.startOfDay(for: date)
        return day >= calendar.startOfDay(for: start) && day <= calendar.startOfDay(for: end)
    }

    func defaultScoresDate(referenceDate: Date = Date(), calendar: Calendar) -> Date {
        var eastern = calendar
        eastern.timeZone = TimeZone(identifier: "America/New_York") ?? .current

        if contains(referenceDate, calendar: eastern) {
            let now = eastern.startOfDay(for: referenceDate)
            guard
                let seasonStart = eastern.date(from: DateComponents(year: startYear, month: 8, day: 1)),
                let seasonEnd = eastern.date(from: DateComponents(year: startYear, month: 12, day: 31))
            else { return now }

            var cursor = seasonStart
            var candidate = now
            while cursor <= min(now, seasonEnd) {
                if eastern.component(.weekday, from: cursor) == 6 {
                    candidate = cursor
                }
                guard let next = eastern.date(byAdding: .day, value: 1, to: cursor) else { break }
                cursor = next
            }
            return candidate
        }

        // Prior seasons: mid-November Friday (typical late regular season / playoffs).
        let components = DateComponents(year: startYear, month: 11, day: 15)
        guard var date = eastern.date(from: components) else {
            return eastern.date(from: DateComponents(year: startYear, month: 9, day: 1)) ?? referenceDate
        }
        while eastern.component(.weekday, from: date) != 6 {
            guard let next = eastern.date(byAdding: .day, value: 1, to: date) else { break }
            date = next
        }
        return eastern.startOfDay(for: date)
    }

    func scoresDateRange(calendar: Calendar) -> ClosedRange<Date>? {
        var eastern = calendar
        eastern.timeZone = TimeZone(identifier: "America/New_York") ?? .current
        guard
            let lower = eastern.date(from: DateComponents(year: startYear, month: 8, day: 1)),
            let upper = eastern.date(from: DateComponents(year: startYear + 1, month: 2, day: 15))
        else { return nil }
        return eastern.startOfDay(for: lower) ... eastern.startOfDay(for: upper)
    }
}

private extension String {
    func padStart(_ length: Int, with character: Character) -> String {
        if count >= length { return self }
        return String(repeating: character, count: length - count) + self
    }
}