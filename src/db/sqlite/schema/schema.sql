CREATE TABLE IF NOT EXISTS guild(id TEXT PRIMARY KEY, value TEXT NOT NULL);

CREATE TABLE IF NOT EXISTS config(id TEXT PRIMARY KEY, value TEXT NOT NULL);

-- Feature configuration
INSERT OR IGNORE INTO config(id, value)
VALUES
  ('fun_ai', 'true'),
  ('fun_blunt', 'true'),
  ('fun_level', 'true'),
  ('fun_roleplay', 'false'),
  ('call_music', 'true'),
  ('call_tts', 'true'),
  ('util_scripting', 'false');

-- db!!
CREATE TABLE IF NOT EXISTS warnings_data(
  warning_id INTEGER PRIMARY KEY,
  user_id TEXT NOT NULL,
  moderator_id TEXT NOT NULL,
  reason TEXT NOT NULL,
  created_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS level_user(
  user_id TEXT PRIMARY KEY,
  xp INTEGER NOT NULL DEFAULT 0,
  level INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS blunt_data(
  id INTEGER PRIMARY KEY,
  holder_id TEXT,
  created_at INTEGER NOT NULL,
  passed_at INTEGER
);

CREATE TABLE IF NOT EXISTS blunt_user(
  user_id TEXT PRIMARY KEY,
  passes INTEGER NOT NULL DEFAULT 0,
  puffs INTEGER NOT NULL DEFAULT 0,
  steals INTEGER NOT NULL DEFAULT 0
);
