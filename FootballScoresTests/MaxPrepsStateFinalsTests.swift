import XCTest
@testable import FootballScores

final class MaxPrepsStateFinalsTests: XCTestCase {
    func testParsesClass6AStateFinal() throws {
        let snippet = """
        <span class="round-name" title="Finals" >Finals</span>
        <div class='championbox'><span class='championname'>Trinity Shamrocks</span></div>
        <ul class="teams" >
        <li class="team matchloser" data-school-id="x" ><span class="mascotimage" ></span><span class="name" ><a href="/ky/union/ryle-raiders/football/24-25/schedule/" >Ryle</a></span><a class="result" href="https://www.maxpreps.com/ky/football/game/ryle-union-vs-trinity-louisville/12-7-2024/?c=93d10cc6-d22a-45dd-8e30-6e87adb5755f" >23</a></li>
        <li class="team matchwinner" data-school-id="y" ><span class="mascotimage" ></span><span class="name" ><a href="/ky/louisville/trinity-shamrocks/football/24-25/schedule/" >Trinity</a></span><a class="result" href="https://www.maxpreps.com/ky/football/game/ryle-union-vs-trinity-louisville/12-7-2024/?c=93d10cc6-d22a-45dd-8e30-6e87adb5755f" >42</a></li>
        </ul>
        """

        let game = try XCTUnwrap(MaxPrepsStateFinals.parseStateFinal(html: snippet, classLabel: "Class 6A"))
        XCTAssertEqual(game.detail, "Class 6A")
        XCTAssertEqual(game.away.name, "Ryle")
        XCTAssertEqual(game.away.score, 23)
        XCTAssertEqual(game.home.name, "Trinity")
        XCTAssertEqual(game.home.score, 42)
        XCTAssertTrue(game.home.isWinner)
    }

    func testParsesBracketLinksForSeasonYear() {
        let html = """
        "https://www.maxpreps.com/tournament/hb5KURL8Ee-A2Aqb9tl3hA/ncpSSxL8Ee-A2Aqb9tl3hA/football-24/2024-kentucky-high-school-football-playoff-brackets-khsaa-class-6a.htm"
        "https://www.maxpreps.com/tournament/hb5KURL8Ee-A2Aqb9tl3hA/hb5KUhL8Ee-A2Aqb9tl3hA/football-24/2024-kentucky-high-school-football-playoff-brackets-khsaa-class-1a.htm"
        """
        let links = MaxPrepsStateFinals.parseBracketLinks(in: html, startYear: 2024)
        XCTAssertEqual(links.count, 2)
        XCTAssertNotNil(links[6])
        XCTAssertNotNil(links[1])
    }
}