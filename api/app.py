"""HTTP API over the local FootballScores Postgres database."""

from __future__ import annotations

import os
import re
from contextlib import asynccontextmanager
from datetime import date, datetime
from typing import Any
from uuid import UUID
from zoneinfo import ZoneInfo

import psycopg
from fastapi import FastAPI, HTTPException, Query
from fastapi.middleware.cors import CORSMiddleware
from psycopg.rows import dict_row
from pydantic import BaseModel, Field

from api.crowd_scores import CrowdResolution, resolve_crowd_scores, winners_from_scores

EASTERN = ZoneInfo("America/New_York")
DEFAULT_DSN = "postgresql://footballscores:footballscores@localhost:5432/footballscores"


def _dsn() -> str:
    return os.environ.get("DATABASE_URL", DEFAULT_DSN)


@asynccontextmanager
async def lifespan(_app: FastAPI):
    yield


app = FastAPI(title="KY Football Scores API", version="1.0.0", lifespan=lifespan)
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["GET", "POST"],
    allow_headers=["*"],
)

_REPORTER_ID = re.compile(r"^[A-Za-z0-9_-]{8,64}$")


class CrowdScoreSubmission(BaseModel):
    contest_id: str = Field(..., alias="contestId")
    reporter_id: str = Field(..., alias="reporterId")
    away_score: int = Field(..., alias="awayScore", ge=0, le=999)
    home_score: int = Field(..., alias="homeScore", ge=0, le=999)

    model_config = {"populate_by_name": True}


def _connect() -> psycopg.Connection:
    return psycopg.connect(_dsn(), row_factory=dict_row)


def _status_label(status: str) -> str:
    return {
        "pregame": "Scheduled",
        "in_progress": "Live",
        "boxscore": "Final",
        "score_not_reported": "No score",
    }.get(status, "—")


def _iso(dt: datetime) -> str:
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=EASTERN)
    return dt.isoformat()


def _crowd_payload(resolution: CrowdResolution) -> dict[str, Any]:
    return {
        "state": resolution.state,
        "awayScore": resolution.away_score,
        "homeScore": resolution.home_score,
        "submissionCount": resolution.submission_count,
        "agreementCount": resolution.agreement_count,
    }


def _fetch_crowd_resolutions(
    cur: psycopg.Cursor, contest_ids: list[str]
) -> dict[str, CrowdResolution]:
    if not contest_ids:
        return {}
    cur.execute(
        """
        SELECT contest_id::text, away_score, home_score
        FROM crowd_score_submissions
        WHERE contest_id = ANY(%s::uuid[])
        ORDER BY contest_id, submitted_at
        """,
        (contest_ids,),
    )
    by_contest: dict[str, list[tuple[int, int]]] = {}
    for row in cur.fetchall():
        cid = row["contest_id"]
        by_contest.setdefault(cid, []).append((row["away_score"], row["home_score"]))
    return {cid: resolve_crowd_scores(pairs) for cid, pairs in by_contest.items()}


def _apply_crowd_resolution(
    away: dict[str, Any],
    home: dict[str, Any],
    status: str,
    detail: str,
    resolution: CrowdResolution | None,
) -> tuple[dict[str, Any], dict[str, Any], str, str, bool]:
    if resolution is None or resolution.state != "accepted":
        return away, home, status, detail, False
    away_winner, home_winner = winners_from_scores(resolution.away_score, resolution.home_score)
    away = {**away, "score": resolution.away_score, "isWinner": away_winner}
    home = {**home, "score": resolution.home_score, "isWinner": home_winner}
    status = "boxscore"
    detail = "Final (crowd)"
    return away, home, status, detail, True


@app.get("/health")
def health() -> dict[str, str]:
    with _connect() as conn, conn.cursor() as cur:
        cur.execute("SELECT 1 AS ok")
        cur.fetchone()
    return {"status": "ok"}


@app.get("/v1/seasons")
def list_seasons() -> list[dict[str, Any]]:
    with _connect() as conn, conn.cursor() as cur:
        cur.execute(
            """
            SELECT s.slug, s.start_year, COUNT(g.contest_id)::int AS game_count
            FROM seasons s
            LEFT JOIN games g ON g.season_slug = s.slug
            GROUP BY s.slug, s.start_year
            ORDER BY s.start_year DESC
            """
        )
        rows = cur.fetchall()
    return [
        {"slug": row["slug"], "startYear": row["start_year"], "gameCount": row["game_count"]}
        for row in rows
    ]


@app.get("/v1/teams")
def list_teams() -> list[dict[str, Any]]:
    with _connect() as conn, conn.cursor() as cur:
        cur.execute(
            """
            SELECT id, name, city, maxpreps_path
            FROM schools
            ORDER BY name
            """
        )
        rows = cur.fetchall()
    return [
        {
            "id": row["id"],
            "name": row["name"],
            "city": row["city"],
            "maxPrepsPath": row["maxpreps_path"],
        }
        for row in rows
    ]


@app.get("/v1/scoreboard")
def scoreboard(
    season: str = Query(..., description="MaxPreps season slug, e.g. 24-25"),
    date: date = Query(..., alias="date", description="Calendar date in US/Eastern"),
) -> dict[str, Any]:
    with _connect() as conn, conn.cursor() as cur:
        cur.execute("SELECT 1 FROM seasons WHERE slug = %s", (season,))
        if cur.fetchone() is None:
            raise HTTPException(status_code=404, detail=f"Season {season} is not in the database.")

        cur.execute(
            """
            SELECT
                g.contest_id::text AS contest_id,
                g.game_date,
                g.status,
                g.detail,
                g.game_url,
                away_s.id AS away_id,
                away_s.name AS away_name,
                away.score AS away_score,
                away.is_winner AS away_winner,
                home_s.id AS home_id,
                home_s.name AS home_name,
                home.score AS home_score,
                home.is_winner AS home_winner
            FROM games g
            JOIN game_participants away
                ON away.contest_id = g.contest_id AND away.side = 'away'
            JOIN schools away_s ON away_s.id = away.school_id
            JOIN game_participants home
                ON home.contest_id = g.contest_id AND home.side = 'home'
            JOIN schools home_s ON home_s.id = home.school_id
            WHERE g.season_slug = %s
              AND (g.game_date AT TIME ZONE 'America/New_York')::date = %s
            ORDER BY g.game_date, away_s.name
            """,
            (season, date),
        )
        rows = cur.fetchall()
        contest_ids = [row["contest_id"] for row in rows]
        crowd_by_contest = _fetch_crowd_resolutions(cur, contest_ids)

    games = []
    for row in rows:
        away = _team_payload(
            row["away_id"], row["away_name"], row["away_score"], row["away_winner"]
        )
        home = _team_payload(
            row["home_id"], row["home_name"], row["home_score"], row["home_winner"]
        )
        status = row["status"]
        detail = row["detail"] or _status_label(row["status"])
        resolution = crowd_by_contest.get(row["contest_id"])
        away, home, status, detail, crowd_applied = _apply_crowd_resolution(
            away, home, status, detail, resolution
        )
        games.append(
            {
                "id": row["contest_id"],
                "away": away,
                "home": home,
                "status": status,
                "detail": detail,
                "gameURL": row["game_url"],
                "crowd": _crowd_payload(resolution)
                if resolution
                else _crowd_payload(CrowdResolution("none", None, None, 0, 0)),
                "isCrowdSourced": crowd_applied,
            }
        )

    day_start = datetime.combine(date, datetime.min.time(), tzinfo=EASTERN)
    return {
        "date": _iso(day_start),
        "gameCount": len(games),
        "games": games,
    }


@app.get("/v1/game-day")
def game_day(
    season: str = Query(..., description="MaxPreps season slug, e.g. 24-25"),
    date: date = Query(..., alias="date", description="Anchor calendar date in US/Eastern"),
    direction: str = Query(
        "nearest",
        description="nearest (default): closest day with games; previous: prior game day; next: following game day",
    ),
) -> dict[str, Any]:
    if direction not in {"nearest", "previous", "next"}:
        raise HTTPException(status_code=422, detail="direction must be nearest, previous, or next")

    with _connect() as conn, conn.cursor() as cur:
        cur.execute("SELECT 1 FROM seasons WHERE slug = %s", (season,))
        if cur.fetchone() is None:
            raise HTTPException(status_code=404, detail=f"Season {season} is not in the database.")

        if direction == "nearest":
            cur.execute(
                """
                SELECT day, COUNT(*)::int AS game_count
                FROM (
                    SELECT (g.game_date AT TIME ZONE 'America/New_York')::date AS day
                    FROM games g
                    WHERE g.season_slug = %s
                ) season_days
                GROUP BY day
                ORDER BY
                    CASE WHEN day = %s::date THEN 0 ELSE 1 END,
                    ABS(day - %s::date),
                    day DESC
                LIMIT 1
                """,
                (season, date, date),
            )
        elif direction == "previous":
            cur.execute(
                """
                SELECT
                    (g.game_date AT TIME ZONE 'America/New_York')::date AS day,
                    COUNT(*)::int AS game_count
                FROM games g
                WHERE g.season_slug = %s
                  AND (g.game_date AT TIME ZONE 'America/New_York')::date < %s::date
                GROUP BY day
                ORDER BY day DESC
                LIMIT 1
                """,
                (season, date),
            )
        else:
            cur.execute(
                """
                SELECT
                    (g.game_date AT TIME ZONE 'America/New_York')::date AS day,
                    COUNT(*)::int AS game_count
                FROM games g
                WHERE g.season_slug = %s
                  AND (g.game_date AT TIME ZONE 'America/New_York')::date > %s::date
                GROUP BY day
                ORDER BY day ASC
                LIMIT 1
                """,
                (season, date),
            )

        row = cur.fetchone()

    if row is None:
        raise HTTPException(status_code=404, detail="No game day found for that season and direction.")

    day_start = datetime.combine(row["day"], datetime.min.time(), tzinfo=EASTERN)
    return {
        "date": _iso(day_start),
        "gameCount": row["game_count"],
    }


@app.get("/v1/schedule")
def team_schedule(
    school_id: str = Query(..., description="School id, e.g. ky/mayfield/mayfield-cardinals/football"),
    season: str = Query(..., description="MaxPreps season slug"),
) -> list[dict[str, Any]]:
    with _connect() as conn, conn.cursor() as cur:
        cur.execute("SELECT 1 FROM schools WHERE id = %s", (school_id,))
        if cur.fetchone() is None:
            raise HTTPException(status_code=404, detail="School not found.")

        cur.execute(
            """
            SELECT
                g.contest_id::text AS contest_id,
                g.game_date,
                g.status,
                g.detail,
                me.side AS my_side,
                me.score AS my_score,
                me.is_winner AS my_winner,
                opp.school_id AS opp_id,
                opp.score AS opp_score,
                opp.is_winner AS opp_winner,
                opp_s.name AS opp_name
            FROM games g
            JOIN game_participants me
                ON me.contest_id = g.contest_id AND me.school_id = %s
            JOIN game_participants opp
                ON opp.contest_id = g.contest_id AND opp.school_id <> %s
            JOIN schools opp_s ON opp_s.id = opp.school_id
            WHERE g.season_slug = %s
            ORDER BY g.game_date
            """,
            (school_id, school_id, season),
        )
        rows = cur.fetchall()

    games: list[dict[str, Any]] = []
    for row in rows:
        result: str | None = None
        if row["my_winner"]:
            result = "W"
        elif row["opp_winner"]:
            result = "L"
        elif row["my_score"] is not None and row["opp_score"] is not None:
            if row["my_score"] > row["opp_score"]:
                result = "W"
            elif row["my_score"] < row["opp_score"]:
                result = "L"
            else:
                result = "T"

        games.append(
            {
                "id": row["contest_id"],
                "date": _iso(row["game_date"]),
                "opponentName": row["opp_name"],
                "homeAway": row["my_side"],
                "teamScore": row["my_score"],
                "opponentScore": row["opp_score"],
                "result": result,
                "status": row["status"],
                "detail": row["detail"] or _status_label(row["status"]),
            }
        )
    return games


@app.post("/v1/crowd-scores")
def submit_crowd_score(body: CrowdScoreSubmission) -> dict[str, Any]:
    if not _REPORTER_ID.match(body.reporter_id):
        raise HTTPException(status_code=422, detail="reporterId must be 8–64 alphanumeric characters.")

    try:
        contest_uuid = UUID(body.contest_id)
    except ValueError as exc:
        raise HTTPException(status_code=422, detail="contestId must be a UUID.") from exc

    with _connect() as conn, conn.cursor() as cur:
        cur.execute("SELECT 1 FROM games WHERE contest_id = %s", (contest_uuid,))
        if cur.fetchone() is None:
            raise HTTPException(status_code=404, detail="Game not found.")

        cur.execute(
            """
            INSERT INTO crowd_score_submissions (contest_id, reporter_id, away_score, home_score)
            VALUES (%s, %s, %s, %s)
            ON CONFLICT (contest_id, reporter_id) DO UPDATE SET
                away_score = EXCLUDED.away_score,
                home_score = EXCLUDED.home_score,
                submitted_at = NOW()
            """,
            (contest_uuid, body.reporter_id, body.away_score, body.home_score),
        )
        conn.commit()

        resolution = _fetch_crowd_resolutions(cur, [body.contest_id]).get(body.contest_id)
        if resolution is None:
            resolution = CrowdResolution("none", None, None, 0, 0)

    return {
        "contestId": body.contest_id,
        "crowd": _crowd_payload(resolution),
        "isCrowdSourced": resolution.state == "accepted",
    }


def _team_payload(school_id: str, name: str, score: int | None, is_winner: bool) -> dict[str, Any]:
    team_slug = "".join(ch if ch.isalnum() else "-" for ch in name.lower())
    while "--" in team_slug:
        team_slug = team_slug.replace("--", "-")
    team_slug = team_slug.strip("-")
    return {
        "id": team_slug or school_id,
        "name": name,
        "rank": None,
        "score": score,
        "isWinner": bool(is_winner),
    }