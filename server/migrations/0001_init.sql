-- Trinity Siege 週次チャレンジ（SERVER_SPEC.md §11）
CREATE TABLE players (
  id            TEXT PRIMARY KEY,
  auth_kind     TEXT NOT NULL DEFAULT 'save',
  auth_key      TEXT NOT NULL,
  display_name  TEXT NOT NULL,
  token_hash    TEXT NOT NULL,
  banned        INTEGER NOT NULL DEFAULT 0,
  created_at    INTEGER NOT NULL,
  updated_at    INTEGER NOT NULL
);
CREATE UNIQUE INDEX idx_players_auth ON players(auth_kind, auth_key);
CREATE UNIQUE INDEX idx_players_token ON players(token_hash);

CREATE TABLE weeks (
  id                  TEXT PRIMARY KEY,
  starts_at           INTEGER NOT NULL,
  ends_at             INTEGER NOT NULL,
  champion_lineup     TEXT NOT NULL,
  champion_name       TEXT NOT NULL,
  champion_player_id  TEXT,
  status              TEXT NOT NULL CHECK (status IN ('open','closed')),
  closed_at           INTEGER
);

CREATE TABLE attempts (
  id                 TEXT PRIMARY KEY,
  player_id          TEXT NOT NULL REFERENCES players(id),
  week_id            TEXT NOT NULL REFERENCES weeks(id),
  seed               INTEGER NOT NULL,
  deck               TEXT NOT NULL,
  leader_id          TEXT NOT NULL,
  rules_version      TEXT NOT NULL,
  rounds_completed   INTEGER NOT NULL DEFAULT 0,
  rounds             TEXT NOT NULL DEFAULT '[]',
  status             TEXT NOT NULL CHECK (status IN ('active','finished','submitted','rejected','abandoned')),
  created_at         INTEGER NOT NULL,
  updated_at         INTEGER NOT NULL
);
CREATE INDEX idx_attempts_player_week ON attempts(player_id, week_id);

CREATE TABLE entries (
  id                TEXT PRIMARY KEY,
  week_id           TEXT NOT NULL REFERENCES weeks(id),
  player_id         TEXT NOT NULL REFERENCES players(id),
  attempt_id        TEXT NOT NULL UNIQUE REFERENCES attempts(id),
  round_wins        INTEGER NOT NULL,
  round_losses      INTEGER NOT NULL,
  towers_destroyed  INTEGER NOT NULL,
  own_tower_hp      INTEGER NOT NULL,
  replay            TEXT NOT NULL,
  rules_version     TEXT NOT NULL,
  status            TEXT NOT NULL DEFAULT 'ok' CHECK (status IN ('ok','suspect')),
  status_locked     INTEGER NOT NULL DEFAULT 0,
  verified_ok       INTEGER NOT NULL DEFAULT 0,
  verified_ng       INTEGER NOT NULL DEFAULT 0,
  submitted_at      INTEGER NOT NULL,
  UNIQUE (week_id, player_id)
);
CREATE INDEX idx_entries_rank ON entries(week_id, status, round_wins DESC, towers_destroyed DESC, own_tower_hp DESC, submitted_at ASC);

CREATE TABLE verifications (
  entry_id    TEXT NOT NULL REFERENCES entries(id),
  player_id   TEXT NOT NULL REFERENCES players(id),
  match       INTEGER NOT NULL,
  rounds      TEXT NOT NULL,
  created_at  INTEGER NOT NULL,
  PRIMARY KEY (entry_id, player_id)
);

CREATE TABLE rejections (
  id          INTEGER PRIMARY KEY AUTOINCREMENT,
  attempt_id  TEXT NOT NULL,
  player_id   TEXT NOT NULL,
  check_id    TEXT NOT NULL,
  detail      TEXT NOT NULL,
  created_at  INTEGER NOT NULL
);
CREATE INDEX idx_rejections_player ON rejections(player_id, created_at);

CREATE TABLE rate_counters (
  key         TEXT PRIMARY KEY,
  count       INTEGER NOT NULL,
  expires_at  INTEGER NOT NULL
);
