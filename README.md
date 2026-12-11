# KY Football Scores (iPhone)

Native **SwiftUI** app that shows **Kentucky high school varsity football** scores by date.

## Run on your iPhone or simulator

1. Install [Xcode](https://developer.apple.com/xcode/) (full Xcode, not only Command Line Tools).
2. Open `FootballScores.xcodeproj` in Xcode.
3. Select an iPhone simulator or your device, then press **Run** (⌘R).

On a physical device, set your **Team** under *Signing & Capabilities* for the `FootballScores` target.

## Features

- Statewide KY football scoreboard for any date (calendar + previous/next day).
- **Season picker** (shared on Scores and Teams): last **10 football seasons** (e.g. 2016–17 through current).
- **Teams** tab: searchable A–Z list; tap a school to see its **in-app schedule** for the selected season (W/L, scores, home/away).
- Scores date picker is limited to the selected season’s window (Aug–Feb).
- Pull to refresh.
- Live / final / scheduled status from the scoreboard.
- **Crowd scores** (seasons loaded from the local API): tap a game to report the score on game night. One report is enough to show; if multiple fans enter the same score it is treated as verified; conflicting reports stay hidden until two entries match.
- Link to each game on MaxPreps; **About** tab links to KHSAA and MaxPreps.

## Data source

Scores are loaded from the public [MaxPreps Kentucky football scoreboard](https://www.maxpreps.com/ky/football/scores/) HTML (same dates as their `?date=M/D/YYYY` URLs). For the official KHSAA / ArbiterSports board, use the link in the app’s About tab.

## Local Postgres + API

```bash
docker compose up -d
python3 -m venv .venv && .venv/bin/pip install -r scripts/requirements.txt
.venv/bin/python scripts/backfill_season.py --season 24-25
.venv/bin/python scripts/seed_demo_mayfield_2728.py
```

The **27-28 · Mayfield demo** season (seed script) loads only Mayfield’s schedule with sample finals, a live game (Sep 27, 2027), and upcoming games for crowd-score practice.

- **Postgres:** `postgresql://footballscores:footballscores@localhost:5432/footballscores`
- **HTTP API:** `http://127.0.0.1:8787` (Docker `api` service with `--reload`; same port if you run `uvicorn api.app:app --reload --port 8787` on the host). After pulling API changes, run `docker compose restart api` if crowd score submit returns 404.
- **Schema:** `db/schema.sql` (applied automatically by the backfill script)

The iOS app calls the API first for seasons that exist in the database (`24-25` after backfill), then falls back to MaxPreps. Simulator default base URL is `http://127.0.0.1:8787`. On a physical iPhone, set User Defaults key `FootballScoresAPIBaseURL` to your Mac’s LAN address (e.g. `http://192.168.1.10:8787`).

## Project layout

```
FootballScores/
  FootballScoresApp.swift      App entry
  Models/                      Game types
  Services/                    Network + HTML parsing
  ViewModels/                  Scores screen state
  Views/                       SwiftUI UI
FootballScoresTests/           Parser unit test
```

## Tests

In Xcode: **Product → Test** (⌘U) to run `MaxPrepsScoresParserTests`.