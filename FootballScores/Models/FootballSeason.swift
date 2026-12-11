import Foundation

struct FootballSeason: Identifiable, Hashable, Sendable {
    /// MaxPreps slug, e.g. `25-26`
    let slug: String
    /// Calendar year when the season starts (fall kickoff).
    let startYear: Int
    /// Synthetic season in the local API (not on MaxPreps statewide).
    let isDemo: Bool

    init(slug: String, startYear: Int, isDemo: Bool = false) {
        self.slug = slug
        self.startYear = startYear
        self.isDemo = isDemo
    }

    var id: String { slug }

    /// Mayfield-only demo schedule in Postgres (`scripts/seed_demo_mayfield_2728.py`).
    static let mayfieldDemo2728 = FootballSeason(slug: "27-28", startYear: 2027, isDemo: true)

    var label: String {
        let end = startYear + 1
        let base = "\(startYear)-\(String(end % 100).padStart(2, with: "0"))"
        return isDemo ? "\(base) · Mayfield demo" : base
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

    static var easternCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York") ?? .current
        return calendar
    }

    /// Inclusive scoreboard window: August 1 through February 28/29 after the season starts.
    func scoreboardRange(calendar: Calendar = easternCalendar) -> ClosedRange<Date> {
        let start = calendar.date(from: DateComponents(year: startYear, month: 8, day: 1)) ?? .distantPast
        let end = calendar.date(from: DateComponents(year: startYear + 1, month: 2, day: 28)) ?? .distantFuture
        return start ... end
    }

    func clampedScoreboardDate(_ date: Date, calendar: Calendar = easternCalendar) -> Date {
        let range = scoreboardRange(calendar: calendar)
        if date < range.lowerBound { return range.lowerBound }
        if date > range.upperBound { return range.upperBound }
        return calendar.startOfDay(for: date)
    }

    func defaultScoreboardDate(reference: Date = Date(), calendar: Calendar = easternCalendar) -> Date {
        if isDemo, slug == Self.mayfieldDemo2728.slug,
           let demoNight = calendar.date(from: DateComponents(year: startYear, month: 9, day: 27)) {
            return calendar.startOfDay(for: demoNight)
        }
        let range = scoreboardRange(calendar: calendar)
        let today = calendar.startOfDay(for: reference)
        if range.contains(today) { return today }
        if today < range.lowerBound { return range.lowerBound }
        return range.upperBound
    }
}

private extension String {
    func padStart(_ length: Int, with character: Character) -> String {
        if count >= length { return self }
        return String(repeating: character, count: length - count) + self
    }
}