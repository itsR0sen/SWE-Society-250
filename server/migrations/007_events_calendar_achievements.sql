-- 007_events_calendar_achievements.sql
-- Forward-only migration: events, calendar_entries, achievements (single featured live)

CREATE TABLE events (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  title TEXT NOT NULL CHECK (char_length(trim(title)) > 0),
  start_at TIMESTAMPTZ NOT NULL,
  ends_at TIMESTAMPTZ,
  venue TEXT NOT NULL DEFAULT '',
  organizer TEXT NOT NULL DEFAULT 'SUST SWE Society',
  description TEXT NOT NULL DEFAULT '',
  cover_url TEXT,
  register_url TEXT,
  created_by_person_id UUID REFERENCES persons(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_events_start_at ON events (start_at ASC, id ASC);

CREATE TABLE calendar_entries (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  entry_date DATE NOT NULL,
  title TEXT NOT NULL CHECK (char_length(trim(title)) > 0),
  category TEXT NOT NULL CHECK (category IN ('exam', 'holiday', 'deadline', 'society')),
  source_url TEXT,
  created_by_person_id UUID REFERENCES persons(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_calendar_entries_date ON calendar_entries (entry_date ASC, id ASC);

CREATE TABLE achievements (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  title TEXT NOT NULL CHECK (char_length(trim(title)) > 0),
  people TEXT NOT NULL CHECK (char_length(trim(people)) > 0),
  category TEXT NOT NULL CHECK (
    category IN ('contest', 'research', 'job', 'hackathon', 'scholarship')
  ),
  achieved_date DATE NOT NULL,
  description TEXT NOT NULL DEFAULT '',
  image_url TEXT,
  status TEXT NOT NULL DEFAULT 'pending' CHECK (
    status IN ('pending', 'live', 'rejected', 'needs_edit')
  ),
  featured BOOLEAN NOT NULL DEFAULT FALSE,
  submitted_by_person_id UUID NOT NULL REFERENCES persons(id) ON DELETE CASCADE,
  moderated_by_person_id UUID REFERENCES persons(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE UNIQUE INDEX uq_achievements_single_featured_live
  ON achievements (featured)
  WHERE featured = TRUE AND status = 'live';

CREATE INDEX idx_achievements_status_date
  ON achievements (status, featured DESC, achieved_date DESC, id DESC);
