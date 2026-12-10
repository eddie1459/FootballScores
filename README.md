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
- Link to each game on MaxPreps; **About** tab links to KHSAA and MaxPreps.

## Data source

Scores are loaded from the public [MaxPreps Kentucky football scoreboard](https://www.maxpreps.com/ky/football/scores/) HTML (same dates as their `?date=M/D/YYYY` URLs). For the official KHSAA / ArbiterSports board, use the link in the app’s About tab.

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