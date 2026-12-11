"""Fetch and parse MaxPreps KY football pages (mirrors iOS parsers)."""

from __future__ import annotations

import json
import re
import time
import urllib.error
import urllib.request
from dataclasses import dataclass
from datetime import datetime
from typing import Any
from zoneinfo import ZoneInfo

DESKTOP_UA = (
    "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
    "AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"
)
EASTERN = ZoneInfo("America/New_York")

SCHOOLS_URL = "https://www.maxpreps.com/ky/football/schools/"

# Matches FootballScores/Services/MaxPrepsScheduleParser.swift indices
_CONTEST_ID = 1
_HAS_RESULT = 4
_DETAILS = 6
_DATE = 11
_CONTEST_STATE = 16
_CURRENT_TEAM = 37
_OPPONENT_TEAM = 38
_TEAM_RESULT = 5
_TEAM_SCORE = 6
_TEAM_HOME_AWAY = 11
_TEAM_NAME = 19
_TEAM_SCHEDULE_URL = 13


@dataclass(frozen=True)
class School:
    id: str
    name: str
    city: str
    maxpreps_path: str

    def schedule_url(self, season_slug: str) -> str:
        return f"https://www.maxpreps.com{self.maxpreps_path}{season_slug}/schedule/"


@dataclass(frozen=True)
class ParsedSide:
    school_id: str
    name: str
    city: str
    side: str
    score: int | None
    is_winner: bool


@dataclass(frozen=True)
class ParsedGame:
    contest_id: str
    game_date: datetime
    status: str
    detail: str
    sides: tuple[ParsedSide, ParsedSide]


def fetch_html(url: str, *, delay_sec: float = 0.35) -> str:
    if delay_sec > 0:
        time.sleep(delay_sec)
    request = urllib.request.Request(url, headers={"User-Agent": DESKTOP_UA})
    with urllib.request.urlopen(request, timeout=120) as response:
        data = response.read()
    text = data.decode("utf-8", errors="replace")
    if not text:
        raise RuntimeError(f"Empty body for {url}")
    return text


def parse_schools(html: str) -> list[School]:
    pattern = re.compile(r'href="(/ky/[^"]+/football/)"')
    seen: set[str] = set()
    schools: list[School] = []

    for match in pattern.finditer(html):
        path = match.group(1)
        if path in seen:
            continue
        seen.add(path)

        search = f'href="{path}"'
        idx = html.find(search)
        name = _school_name_from_html(html, idx, path)
        city = _city_from_path(path)
        school_id = path.strip("/")
        schools.append(School(id=school_id, name=name, city=city, maxpreps_path=path))

    schools.sort(key=lambda s: s.name.casefold())
    return schools


def parse_schedule_games(html: str) -> list[ParsedGame]:
    rows = _contests_from_html(html)
    games: list[ParsedGame] = []
    for row in rows:
        game = _decode_game(row)
        if game is not None:
            games.append(game)
    games.sort(key=lambda g: g.game_date)
    return games


def _school_name_from_html(html: str, href_idx: int, path: str) -> str:
    if href_idx >= 0:
        chunk = html[href_idx : href_idx + 600]
        alt = re.search(r'alt="([^"]+)"', chunk)
        if alt:
            return _title_case(alt.group(1).strip())
    parts = path.strip("/").split("/")
    if len(parts) >= 3:
        return _title_case(parts[2].replace("-", " "))
    return path


def _city_from_path(path: str) -> str:
    parts = path.strip("/").split("/")
    if len(parts) >= 2:
        return _title_case(parts[1].replace("-", " "))
    return ""


def _title_case(value: str) -> str:
    words = []
    for word in value.lower().split():
        words.append("-".join(p[:1].upper() + p[1:] for p in word.split("-")))
    return " ".join(words)


def _contests_from_html(html: str) -> list[Any]:
    marker = 'contests\\":'
    marker_idx = html.find(marker)
    if marker_idx < 0:
        return []
    fragment = html[marker_idx + len(marker) :]
    if not fragment.startswith("["):
        return []
    end = _matching_bracket_end(fragment, "[")
    if end is None:
        return []
    arr_text = fragment[:end]
    wrapped = _unescape_rsc('{"contests":' + arr_text + "}")
    payload = json.loads(wrapped)
    rows = payload.get("contests")
    return rows if isinstance(rows, list) else []


def _matching_bracket_end(text: str, open_char: str) -> int | None:
    if not text or text[0] != open_char:
        return None
    close = "]" if open_char == "[" else "}"
    depth = 0
    in_string = False
    escaped = False
    for index, char in enumerate(text):
        if escaped:
            escaped = False
            continue
        if char == "\\":
            escaped = True
            continue
        if char == '"':
            in_string = not in_string
            continue
        if in_string:
            continue
        if char == open_char:
            depth += 1
        elif char == close:
            depth -= 1
            if depth == 0:
                return index + 1
    return None


def _unescape_rsc(text: str) -> str:
    out: list[str] = []
    i = 0
    while i < len(text):
        if text[i] == "\\" and i + 1 < len(text):
            nxt = text[i + 1]
            if nxt == '"':
                out.append('"')
            elif nxt == "\\":
                out.append("\\")
            else:
                out.append("\\")
                out.append(nxt)
            i += 2
        else:
            out.append(text[i])
            i += 1
    return "".join(out)


def _decode_game(row: Any) -> ParsedGame | None:
    if not isinstance(row, list):
        return None

    status_message = row[28] if len(row) > 28 else ""
    if isinstance(status_message, str) and "deleted" in status_message.lower():
        return None

    contest_id = row[_CONTEST_ID] if len(row) > _CONTEST_ID else None
    date_raw = row[_DATE] if len(row) > _DATE else None
    current = row[_CURRENT_TEAM] if len(row) > _CURRENT_TEAM else None
    opponent = row[_OPPONENT_TEAM] if len(row) > _OPPONENT_TEAM else None
    if not isinstance(contest_id, str) or not isinstance(date_raw, str):
        return None
    if not isinstance(current, list) or not isinstance(opponent, list):
        return None

    game_date = _parse_date(date_raw)
    if game_date is None:
        return None

    has_result = bool(row[_HAS_RESULT]) if len(row) > _HAS_RESULT else False
    status = _map_status(row[_CONTEST_STATE] if len(row) > _CONTEST_STATE else None, has_result)
    detail = row[_DETAILS] if len(row) > _DETAILS and isinstance(row[_DETAILS], str) else ""
    detail = detail.strip() or _status_label(status)

    current_side = _decode_side(current)
    opponent_side = _decode_side(opponent)
    if current_side is None or opponent_side is None:
        return None

    return ParsedGame(
        contest_id=contest_id,
        game_date=game_date,
        status=status,
        detail=detail,
        sides=(current_side, opponent_side),
    )


def _decode_side(team_row: list[Any]) -> ParsedSide | None:
    schedule_url = team_row[_TEAM_SCHEDULE_URL] if len(team_row) > _TEAM_SCHEDULE_URL else None
    if not isinstance(schedule_url, str):
        return None
    path = _football_path_from_url(schedule_url)
    if path is None:
        return None
    name = team_row[_TEAM_NAME] if len(team_row) > _TEAM_NAME else None
    if not isinstance(name, str) or not name.strip():
        name = _school_name_from_html("", -1, path)

    side = _map_home_away(team_row[_TEAM_HOME_AWAY] if len(team_row) > _TEAM_HOME_AWAY else None)
    score = _int_value(team_row[_TEAM_SCORE] if len(team_row) > _TEAM_SCORE else None)
    result = team_row[_TEAM_RESULT] if len(team_row) > _TEAM_RESULT else None
    is_winner = isinstance(result, str) and result.upper() == "W"

    return ParsedSide(
        school_id=path.strip("/"),
        name=name.strip(),
        city=_city_from_path(path),
        side=side,
        score=score,
        is_winner=is_winner,
    )


def _football_path_from_url(url: str) -> str | None:
    match = re.search(r"(/ky/[^/]+/[^/]+/football/)", url)
    return match.group(1) if match else None


def _parse_date(value: str) -> datetime | None:
    if value.endswith("Z"):
        try:
            return datetime.fromisoformat(value.replace("Z", "+00:00"))
        except ValueError:
            pass
    if "+" in value[10:] or value.endswith("+00:00"):
        try:
            return datetime.fromisoformat(value)
        except ValueError:
            pass
    for fmt in ("%Y-%m-%dT%H:%M:%S.%f", "%Y-%m-%dT%H:%M:%S", "%Y-%m-%d"):
        try:
            naive = datetime.strptime(value, fmt)
            return naive.replace(tzinfo=EASTERN)
        except ValueError:
            continue
    return None


def _map_status(raw: Any, has_result: bool) -> str:
    code: int | None
    if isinstance(raw, bool):
        code = None
    elif isinstance(raw, int):
        code = raw
    elif isinstance(raw, float):
        code = int(raw)
    else:
        code = None

    mapped = {
        2: "pregame",
        3: "in_progress",
        4: "boxscore",
        5: "score_not_reported",
    }.get(code or -1, "unknown")
    if mapped == "unknown" and has_result:
        return "boxscore"
    return mapped


def _status_label(status: str) -> str:
    return {
        "pregame": "Scheduled",
        "in_progress": "Live",
        "boxscore": "Final",
        "score_not_reported": "No score",
    }.get(status, "—")


def _map_home_away(raw: Any) -> str:
    value: int | None
    if isinstance(raw, int):
        value = raw
    elif isinstance(raw, float):
        value = int(raw)
    else:
        value = None
    return {0: "home", 1: "away", 2: "neutral"}.get(value, "unknown")


def _int_value(raw: Any) -> int | None:
    if isinstance(raw, int):
        return raw
    if isinstance(raw, float):
        return int(raw)
    if isinstance(raw, str) and raw.isdigit():
        return int(raw)
    return None