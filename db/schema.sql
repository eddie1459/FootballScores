-- KY football scores (MaxPreps ingest)

CREATE TABLE IF NOT EXISTS seasons (
    slug       TEXT PRIMARY KEY,
    start_year INT  NOT NULL
);

CREATE TABLE IF NOT EXISTS schools (
    id             TEXT PRIMARY KEY,
    name           TEXT NOT NULL,
    city           TEXT NOT NULL DEFAULT '',
    maxpreps_path  TEXT NOT NULL UNIQUE
);

CREATE TABLE IF NOT EXISTS games (
    contest_id   UUID PRIMARY KEY,
    season_slug  TEXT NOT NULL REFERENCES seasons (slug),
    game_date    TIMESTAMPTZ NOT NULL,
    status       TEXT NOT NULL,
    detail       TEXT NOT NULL DEFAULT '',
    game_url     TEXT,
    ingested_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS games_season_date_idx ON games (season_slug, game_date);

CREATE TABLE IF NOT EXISTS game_participants (
    contest_id   UUID NOT NULL REFERENCES games (contest_id) ON DELETE CASCADE,
    school_id    TEXT NOT NULL REFERENCES schools (id),
    side         TEXT NOT NULL CHECK (side IN ('home', 'away', 'neutral', 'unknown')),
    score        INT,
    is_winner    BOOLEAN NOT NULL DEFAULT FALSE,
  PRIMARY KEY (contest_id, school_id)
);

CREATE INDEX IF NOT EXISTS game_participants_school_idx ON game_participants (school_id);

-- Crowd-sourced scores entered from the app on game night (one row per reporter per game).
CREATE TABLE IF NOT EXISTS crowd_score_submissions (
    contest_id   UUID NOT NULL REFERENCES games (contest_id) ON DELETE CASCADE,
    reporter_id  TEXT NOT NULL,
    away_score   INT NOT NULL CHECK (away_score >= 0 AND away_score <= 999),
    home_score   INT NOT NULL CHECK (home_score >= 0 AND home_score <= 999),
    submitted_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (contest_id, reporter_id)
);

CREATE INDEX IF NOT EXISTS crowd_score_submissions_contest_idx
    ON crowd_score_submissions (contest_id);