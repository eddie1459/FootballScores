import XCTest
@testable import FootballScores

final class MaxPrepsScoresParserTests: XCTestCase {
    func testParsesSampleContest() {
        let html = """
        <div id="ctl00_ContentBottom_ContestsPanel" class="contests">
        <span class="contest-count" >1 Games</span>
        <time datetime="2026-12-05T08:00:00.0000000Z" >on Sat, 12/5/2026</time>
        <li class="c" data-contest-id="c9825dff-adf8-4e97-81af-1fff4f7647a2" >
        <div class="contest-box-item" data-contest-state="boxscore" >
        <a href="https://www.maxpreps.com/ky/football/game/dupont-manual-louisville-vs-trinity-louisville/12-5-2026/?c=c9825dff-adf8-4e97-81af-1fff4f7647a2" >
        <ul class="teams" >
        <li data-result="2" class="winner" ><div class="score" >45</div>
        <div class="name" ><span class="rank" >(#1)</span> Trinity</div></li>
        <li data-result="3" class="" ><div class="score" >7</div>
        <div class="name" ><span class="rank" >(#6)</span> DuPont Manual</div></li>
        </ul>
        <div class="details" > Final</div>
        </a></div></li>
        </div>
        <div class="related-scoreboards">
        """

        let board = MaxPrepsScoresParser.parse(html: html, fallbackDate: .now)
        XCTAssertEqual(board.games.count, 1)
        let game = try XCTUnwrap(board.games.first)
        XCTAssertEqual(game.away.name, "Trinity")
        XCTAssertEqual(game.away.score, 45)
        XCTAssertTrue(game.away.isWinner)
        XCTAssertEqual(game.home.name, "DuPont Manual")
        XCTAssertEqual(game.home.score, 7)
        XCTAssertEqual(game.status, .boxscore)
    }
}