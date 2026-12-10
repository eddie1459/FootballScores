import XCTest
@testable import FootballScores

final class FootballSeasonTests: XCTestCase {
    func testRecentSeasonsCount() {
        XCTAssertEqual(FootballSeason.recent(count: 10).count, 10)
    }

    func testSeasonScheduleURL() {
        let team = SchoolTeam(
            id: "ky/louisville/trinity-shamrocks/football",
            name: "Trinity",
            city: "Louisville",
            maxPrepsPath: "/ky/louisville/trinity-shamrocks/football/"
        )
        let season = FootballSeason(slug: "24-25", startYear: 2024)
        XCTAssertEqual(
            team.seasonScheduleURL(for: season)?.absoluteString,
            "https://www.maxpreps.com/ky/louisville/trinity-shamrocks/football/24-25/schedule/"
        )
    }
}