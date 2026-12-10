import XCTest
@testable import FootballScores

final class MaxPrepsScheduleParserTests: XCTestCase {
    func testParsesEmbeddedContestsFromSavedScheduleHTML() throws {
        let htmlURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("_sched.html")

        guard FileManager.default.fileExists(atPath: htmlURL.path) else {
            throw XCTSkip("Fixture _sched.html not present")
        }

        let html = try String(contentsOf: htmlURL, encoding: .utf8)
        let games = MaxPrepsScheduleParser.parse(html: html)

        XCTAssertEqual(games.count, 21)
        XCTAssertEqual(games.first?.opponentName, "Springfield (OH)")
    }

    func testParsesMayfield2425ScheduleWithoutTimezoneOnDates() throws {
        let htmlURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("_mayfield_2425.html")

        guard FileManager.default.fileExists(atPath: htmlURL.path) else {
            throw XCTSkip("Fixture _mayfield_2425.html not present")
        }

        let html = try String(contentsOf: htmlURL, encoding: .utf8)
        let games = MaxPrepsScheduleParser.parse(html: html)

        XCTAssertEqual(games.count, 17)
        XCTAssertEqual(games.first?.opponentName, "Owensboro (KY)")
        XCTAssertNotNil(games.first?.date)
    }
}