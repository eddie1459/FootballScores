#!/usr/bin/env python3
"""Seed a Mayfield-only demo season (27-28) for crowd-score and API testing."""

from __future__ import annotations

import argparse
import os
import sys
import uuid
from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo

import psycopg

sys.path.insert(0, str(Path(__file__).resolve().parent))

from backfill_season import (  # noqa: E402
    DEFAULT_DSN,
    apply_schema,
    upsert_game,
    upsert_school,
    upsert_season,
)
from maxpreps_ingest import (  # noqa: E402
    ParsedGame,
    ParsedSide,
    School,
    fetch_html,
    parse_schedule_games,
)

EASTERN = ZoneInfo("America/New_York")
SEASON_SLUG = "27-28"
START_YEAR = 2027
MAYFIELD_ID = "ky/mayfield/mayfield-cardinals/football"
DEMO_NAMESPACE = uuid.UUID("6ba7b810-9dad-11d1-80b4-00c04fd430c8")
FIXTURE = Path(__file__).resolve().parent.parent / "_mayfield_2425.html"


def demo_contest_id(index: int) -> str:
    return str(uuid.uuid5(DEMO_NAMESPACE, f"mayfield-demo-{SEASON_SLUG}-{index}"))


def shift_year(dt: datetime, year_delta: int) -> datetime:
    return dt.replace(year=dt.year + year_delta, tzinfo=EASTERN)


def load_mayfield_template_games() -> list[tuple[datetime, ParsedSide, ParsedSide]]:
    if FIXTURE.is_file():
        rows = parse_schedule_games(FIXTURE.read_text(encoding="utf-8"))
    else:
        url = "https://www.maxpreps.com/ky/mayfield/mayfield-cardinals/football/24-25/schedule/"
        rows = parse_schedule_games(fetch_html(url))

    template: list[tuple[datetime, ParsedSide, ParsedSide]] = []
    for game in rows:
        mayfield_side: ParsedSide | None = None
        opp_side: ParsedSide | None = None
        for side in game.sides:
            if side.school_id == MAYFIELD_ID:
                mayfield_side = side
            else:
                opp_side = side
        if mayfield_side is None or opp_side is None:
            continue
        mf, opp = mayfield_side, opp_side
        if mf.side == "neutral":
            mf = ParsedSide(mf.school_id, mf.name, mf.city, "away", mf.score, mf.is_winner)
            opp = ParsedSide(opp.school_id, opp.name, opp.city, "home", opp.score, opp.is_winner)
        template.append((game.game_date, mf, opp))
    return template


def demo_status(index: int, total: int) -> tuple[str, str, int | None, int | None, int | None, int | None]:
    """Return status, detail, mayfield_score, opp_score, mayfield_winner implied via scores."""
    # Past finals
    if index < 4:
        scores = [(35, 14), (28, 21), (42, 7), (17, 24)]
        mf, opp = scores[index]
        return "boxscore", "Final", mf, opp, mf, opp
    # Live tonight — crowd entry
    if index == 4:
        return "in_progress", "Live", None, None, None, None
    # Upcoming — crowd entry before kickoff
    if index < 8:
        return "pregame", "Scheduled", None, None, None, None
    # Late season sample final + playoff-style
    if index == total - 1:
        return "boxscore", "Final", 31, 28, 31, 28
    return "pregame", "Scheduled", None, None, None, None


def build_demo_games() -> list[ParsedGame]:
    template = load_mayfield_template_games()
    if not template:
        raise RuntimeError("No Mayfield schedule rows found for template.")

    games: list[ParsedGame] = []
    year_delta = START_YEAR - template[0][0].year

    for index, (when, mayfield_side, opp_side) in enumerate(template):
        game_date = shift_year(when, year_delta)
        status, detail, mf_score, opp_score, _, _ = demo_status(index, len(template))

        def scored(side: ParsedSide, score: int | None, opponent_score: int | None) -> ParsedSide:
            is_winner = False
            if score is not None and opponent_score is not None:
                is_winner = score > opponent_score
            return ParsedSide(
                school_id=side.school_id,
                name=side.name,
                city=side.city,
                side=side.side,
                score=score,
                is_winner=is_winner,
            )

        if mayfield_side.side == "home":
            home = scored(mayfield_side, mf_score, opp_score)
            away = scored(opp_side, opp_score, mf_score)
        elif mayfield_side.side == "away":
            away = scored(mayfield_side, mf_score, opp_score)
            home = scored(opp_side, opp_score, mf_score)
        else:
            away = scored(mayfield_side, mf_score, opp_score)
            home = scored(opp_side, opp_score, mf_score)

        games.append(
            ParsedGame(
                contest_id=demo_contest_id(index),
                game_date=game_date,
                status=status,
                detail=detail,
                sides=(away, home),
            )
        )
    return games


def seed(conn: psycopg.Connection) -> None:
    mayfield = School(
        id=MAYFIELD_ID,
        name="Mayfield",
        city="Mayfield, KY",
        maxpreps_path="/ky/mayfield/mayfield-cardinals/football/",
    )
    upsert_season(conn, SEASON_SLUG, START_YEAR)
    upsert_school(conn, mayfield)
    conn.commit()

    games = build_demo_games()
    with conn.transaction():
        for game in games:
            upsert_game(conn, SEASON_SLUG, game)

    print(f"Seeded {len(games)} Mayfield demo games for season {SEASON_SLUG} ({START_YEAR}-{START_YEAR + 1}).")
    live = games[4]
    print(
        "Try crowd scores on the live game:",
        live.game_date.date(),
        f"({live.contest_id})",
    )
    print("Default scoreboard date in-app:", games[4].game_date.date(), "(week 5, in progress)")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dsn", default=os.environ.get("DATABASE_URL", DEFAULT_DSN))
    parser.add_argument("--skip-schema", action="store_true")
    args = parser.parse_args()

    with psycopg.connect(args.dsn) as conn:
        if not args.skip_schema:
            apply_schema(conn)
        seed(conn)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())