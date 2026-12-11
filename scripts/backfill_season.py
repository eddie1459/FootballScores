#!/usr/bin/env python3
"""Backfill one KY football season from MaxPreps team schedules into Postgres."""

from __future__ import annotations

import argparse
import os
import sys
from pathlib import Path

import psycopg

# Allow `python scripts/backfill_season.py` without installing a package.
sys.path.insert(0, str(Path(__file__).resolve().parent))

from maxpreps_ingest import (  # noqa: E402
    SCHOOLS_URL,
    ParsedGame,
    School,
    fetch_html,
    parse_schedule_games,
    parse_schools,
)

DEFAULT_DSN = "postgresql://footballscores:footballscores@localhost:5432/footballscores"
SCHEMA_PATH = Path(__file__).resolve().parent.parent / "db" / "schema.sql"


def apply_schema(conn: psycopg.Connection) -> None:
    sql = SCHEMA_PATH.read_text(encoding="utf-8")
    with conn.cursor() as cur:
        cur.execute(sql)
    conn.commit()


def upsert_season(conn: psycopg.Connection, slug: str, start_year: int) -> None:
    with conn.cursor() as cur:
        cur.execute(
            """
            INSERT INTO seasons (slug, start_year)
            VALUES (%s, %s)
            ON CONFLICT (slug) DO UPDATE SET start_year = EXCLUDED.start_year
            """,
            (slug, start_year),
        )
    conn.commit()


def upsert_school(conn: psycopg.Connection, school: School) -> None:
    with conn.cursor() as cur:
        cur.execute(
            """
            INSERT INTO schools (id, name, city, maxpreps_path)
            VALUES (%s, %s, %s, %s)
            ON CONFLICT (id) DO UPDATE SET
                name = EXCLUDED.name,
                city = EXCLUDED.city,
                maxpreps_path = EXCLUDED.maxpreps_path
            """,
            (school.id, school.name, school.city, school.maxpreps_path),
        )


def upsert_game(conn: psycopg.Connection, season_slug: str, game: ParsedGame) -> None:
    with conn.cursor() as cur:
        cur.execute(
            """
            INSERT INTO games (contest_id, season_slug, game_date, status, detail)
            VALUES (%s::uuid, %s, %s, %s, %s)
            ON CONFLICT (contest_id) DO UPDATE SET
                season_slug = EXCLUDED.season_slug,
                game_date = EXCLUDED.game_date,
                status = EXCLUDED.status,
                detail = EXCLUDED.detail,
                ingested_at = NOW()
            """,
            (game.contest_id, season_slug, game.game_date, game.status, game.detail),
        )
        for side in game.sides:
            cur.execute(
                """
                INSERT INTO schools (id, name, city, maxpreps_path)
                VALUES (%s, %s, %s, %s)
                ON CONFLICT (id) DO UPDATE SET
                    name = EXCLUDED.name,
                    city = EXCLUDED.city,
                    maxpreps_path = EXCLUDED.maxpreps_path
                """,
                (side.school_id, side.name, side.city, _path_from_school_id(side.school_id)),
            )
            cur.execute(
                """
                INSERT INTO game_participants (contest_id, school_id, side, score, is_winner)
                VALUES (%s::uuid, %s, %s, %s, %s)
                ON CONFLICT (contest_id, school_id) DO UPDATE SET
                    side = EXCLUDED.side,
                    score = EXCLUDED.score,
                    is_winner = EXCLUDED.is_winner
                """,
                (game.contest_id, side.school_id, side.side, side.score, side.is_winner),
            )


def _path_from_school_id(school_id: str) -> str:
    return f"/{school_id}/" if not school_id.startswith("/") else school_id


def season_slug_to_start_year(slug: str) -> int:
    start_yy, end_yy = slug.split("-")
    start = int(start_yy)
    end = int(end_yy)
    century = 2000 if start >= 0 else 1900
    start_year = century + start
    # Normalize slugs like 99-00
    if end < start:
        start_year -= 100
    return start_year


def backfill(
    conn: psycopg.Connection,
    season_slug: str,
    *,
    delay_sec: float,
    limit_schools: int | None,
) -> None:
    start_year = season_slug_to_start_year(season_slug)
    upsert_season(conn, season_slug, start_year)

    print("Fetching KY school list…")
    schools_html = fetch_html(SCHOOLS_URL, delay_sec=0)
    schools = parse_schools(schools_html)
    if limit_schools is not None:
        schools = schools[:limit_schools]
    print(f"Found {len(schools)} schools")

    with conn.cursor() as cur:
        for school in schools:
            upsert_school(conn, school)
    conn.commit()

    games_seen: set[str] = set()
    errors: list[str] = []

    for index, school in enumerate(schools, start=1):
        url = school.schedule_url(season_slug)
        label = f"[{index}/{len(schools)}] {school.name}"
        try:
            html = fetch_html(url, delay_sec=delay_sec)
            games = parse_schedule_games(html)
        except Exception as exc:  # noqa: BLE001 — collect and continue
            errors.append(f"{label}: {exc}")
            print(f"{label}: ERROR {exc}")
            continue

        new_games = [g for g in games if g.contest_id not in games_seen]
        for game in games:
            games_seen.add(game.contest_id)

        with conn.transaction():
            for game in games:
                upsert_game(conn, season_slug, game)

        print(f"{label}: {len(games)} games ({len(new_games)} new contests)")

    print()
    print(f"Unique contests ingested: {len(games_seen)}")
    if errors:
        print(f"Schools with errors: {len(errors)}")


def print_summary(conn: psycopg.Connection, season_slug: str) -> None:
    with conn.cursor() as cur:
        cur.execute("SELECT COUNT(*) FROM schools")
        schools = cur.fetchone()[0]
        cur.execute("SELECT COUNT(*) FROM games WHERE season_slug = %s", (season_slug,))
        games = cur.fetchone()[0]
        cur.execute(
            """
            SELECT COUNT(*) FROM game_participants gp
            JOIN games g ON g.contest_id = gp.contest_id
            WHERE g.season_slug = %s
            """,
            (season_slug,),
        )
        participants = cur.fetchone()[0]
    print(f"DB summary — schools: {schools}, games ({season_slug}): {games}, participant rows: {participants}")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--season", default="24-25", help="MaxPreps season slug (default: 24-25)")
    parser.add_argument("--dsn", default=os.environ.get("DATABASE_URL", DEFAULT_DSN))
    parser.add_argument("--delay", type=float, default=0.35, help="Seconds between schedule requests")
    parser.add_argument("--limit-schools", type=int, default=None, help="Debug: only ingest first N schools")
    parser.add_argument("--skip-schema", action="store_true")
    args = parser.parse_args()

    with psycopg.connect(args.dsn) as conn:
        if not args.skip_schema:
            apply_schema(conn)
        backfill(
            conn,
            args.season,
            delay_sec=args.delay,
            limit_schools=args.limit_schools,
        )
        print_summary(conn, args.season)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())