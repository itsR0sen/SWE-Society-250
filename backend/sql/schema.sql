-- SUST SWE Society Normalized PostgreSQL Schema
-- Run via: npm run db:migrate

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- ============================================================================
-- 1. USERS & AUTHENTICATION
-- ============================================================================
CREATE TABLE IF NOT EXISTS users (
  uid UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name TEXT NOT NULL,
  email TEXT NOT NULL UNIQUE,
  password_hash TEXT NOT NULL,
  email_verified BOOLEAN NOT NULL DEFAULT FALSE,
  auth_provider TEXT NOT NULL DEFAULT 'password',
  photo_url TEXT NOT NULL DEFAULT '',
  reg_no TEXT NOT NULL DEFAULT '',
  session TEXT NOT NULL DEFAULT '',
  type TEXT NOT NULL DEFAULT 'student' CHECK (type IN ('student', 'alumni', 'faculty')),
  approved BOOLEAN NOT NULL DEFAULT FALSE,
  is_member BOOLEAN NOT NULL DEFAULT FALSE,
  member_id TEXT UNIQUE,
  role TEXT NOT NULL DEFAULT 'user' CHECK (role IN ('user', 'committee', 'moderator', 'gs', 'advisor')),
  company TEXT NOT NULL DEFAULT '',
  job_role TEXT NOT NULL DEFAULT '',
  location TEXT NOT NULL DEFAULT '',
  domain TEXT NOT NULL DEFAULT '',
  open_to_mentor BOOLEAN NOT NULL DEFAULT FALSE,
  bio TEXT NOT NULL DEFAULT '',
  skills TEXT[] NOT NULL DEFAULT '{}',
  links JSONB NOT NULL DEFAULT '{}'::jsonb,
  onboarding_complete BOOLEAN NOT NULL DEFAULT FALSE,
  last_sign_in_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_users_email_lower ON users (LOWER(email));
CREATE INDEX IF NOT EXISTS idx_users_type_approved ON users (type, approved);
CREATE INDEX IF NOT EXISTS idx_users_role ON users (role);
CREATE INDEX IF NOT EXISTS idx_users_session ON users (session);

CREATE TABLE IF NOT EXISTS email_verification_tokens (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(uid) ON DELETE CASCADE,
  token_hash TEXT NOT NULL UNIQUE,
  expires_at TIMESTAMPTZ NOT NULL,
  used_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_email_verif_user ON email_verification_tokens (user_id);
CREATE INDEX IF NOT EXISTS idx_email_verif_expires ON email_verification_tokens (expires_at);

CREATE TABLE IF NOT EXISTS password_reset_tokens (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(uid) ON DELETE CASCADE,
  token_hash TEXT NOT NULL UNIQUE,
  expires_at TIMESTAMPTZ NOT NULL,
  used_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_pass_reset_user ON password_reset_tokens (user_id);
CREATE INDEX IF NOT EXISTS idx_pass_reset_expires ON password_reset_tokens (expires_at);

CREATE TABLE IF NOT EXISTS refresh_tokens (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(uid) ON DELETE CASCADE,
  token_hash TEXT NOT NULL UNIQUE,
  user_agent TEXT NOT NULL DEFAULT '',
  ip_address TEXT NOT NULL DEFAULT '',
  expires_at TIMESTAMPTZ NOT NULL,
  revoked_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_refresh_tokens_user ON refresh_tokens (user_id);
CREATE INDEX IF NOT EXISTS idx_refresh_tokens_active ON refresh_tokens (user_id) WHERE revoked_at IS NULL;

CREATE SEQUENCE IF NOT EXISTS member_id_seq START WITH 1 INCREMENT BY 1;

-- ============================================================================
-- 2. MODERATED FEED (POSTS, REACTIONS, COMMENTS)
-- ============================================================================
CREATE TABLE IF NOT EXISTS posts (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  author_id UUID NOT NULL REFERENCES users(uid) ON DELETE CASCADE,
  as_society BOOLEAN NOT NULL DEFAULT FALSE,
  text TEXT NOT NULL CHECK (char_length(trim(text)) > 0),
  link_url TEXT,
  image_url TEXT,
  status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'live', 'rejected', 'needs_edit')),
  reject_reason TEXT,
  pinned BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_posts_live_feed ON posts (status, pinned DESC, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_posts_author ON posts (author_id, created_at DESC);

CREATE TABLE IF NOT EXISTS post_reactions (
  post_id UUID NOT NULL REFERENCES posts(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES users(uid) ON DELETE CASCADE,
  type TEXT NOT NULL CHECK (type IN ('like', 'celebrate', 'insightful')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (post_id, user_id)
);

CREATE INDEX IF NOT EXISTS idx_post_reactions_post_type ON post_reactions (post_id, type);

CREATE TABLE IF NOT EXISTS comments (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  post_id UUID NOT NULL REFERENCES posts(id) ON DELETE CASCADE,
  author_id UUID NOT NULL REFERENCES users(uid) ON DELETE CASCADE,
  parent_id UUID REFERENCES comments(id) ON DELETE CASCADE,
  text TEXT NOT NULL CHECK (char_length(trim(text)) > 0),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_comments_post_created ON comments (post_id, created_at ASC);
CREATE INDEX IF NOT EXISTS idx_comments_parent ON comments (parent_id);

-- ============================================================================
-- 3. PEOPLE NETWORK (CONNECTIONS & EXECUTIVE COMMITTEE)
-- ============================================================================
CREATE TABLE IF NOT EXISTS connections (
  pair_id TEXT PRIMARY KEY,
  from_uid UUID NOT NULL REFERENCES users(uid) ON DELETE CASCADE,
  to_uid UUID NOT NULL REFERENCES users(uid) ON DELETE CASCADE,
  status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'accepted')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CHECK (from_uid <> to_uid)
);

CREATE INDEX IF NOT EXISTS idx_connections_from ON connections (from_uid, status);
CREATE INDEX IF NOT EXISTS idx_connections_to ON connections (to_uid, status);

CREATE TABLE IF NOT EXISTS committee_members (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID REFERENCES users(uid) ON DELETE SET NULL,
  name TEXT NOT NULL,
  photo_url TEXT NOT NULL DEFAULT '',
  role_title TEXT NOT NULL,
  group_name TEXT NOT NULL DEFAULT 'Leadership' CHECK (group_name IN ('Leadership', 'Secretaries')),
  session TEXT NOT NULL DEFAULT '',
  sort_order INT NOT NULL DEFAULT 99,
  responsibilities TEXT[] NOT NULL DEFAULT '{}',
  email TEXT NOT NULL DEFAULT '',
  links JSONB NOT NULL DEFAULT '{}'::jsonb,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_committee_sort_order ON committee_members (sort_order ASC);

-- ============================================================================
-- 4. EVENTS & ACADEMIC CALENDAR
-- ============================================================================
CREATE TABLE IF NOT EXISTS events (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  title TEXT NOT NULL,
  start_at TIMESTAMPTZ NOT NULL,
  venue TEXT NOT NULL DEFAULT '',
  organizer TEXT NOT NULL DEFAULT 'SUST SWE Society',
  description TEXT NOT NULL DEFAULT '',
  cover_url TEXT,
  register_url TEXT,
  created_by UUID REFERENCES users(uid) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_events_start_at ON events (start_at ASC);

CREATE TABLE IF NOT EXISTS calendar_entries (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  entry_date DATE NOT NULL,
  title TEXT NOT NULL,
  category TEXT NOT NULL CHECK (category IN ('exam', 'holiday', 'deadline', 'society')),
  source_url TEXT,
  created_by UUID REFERENCES users(uid) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_calendar_entry_date ON calendar_entries (entry_date ASC);

-- ============================================================================
-- 5. ACHIEVEMENT WALL
-- ============================================================================
CREATE TABLE IF NOT EXISTS achievements (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  title TEXT NOT NULL,
  people TEXT NOT NULL,
  category TEXT NOT NULL CHECK (category IN ('contest', 'research', 'job', 'hackathon', 'scholarship')),
  achieved_date DATE NOT NULL,
  description TEXT NOT NULL DEFAULT '',
  image_url TEXT,
  status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'live', 'rejected', 'needs_edit')),
  featured BOOLEAN NOT NULL DEFAULT FALSE,
  submitted_by UUID NOT NULL REFERENCES users(uid) ON DELETE CASCADE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_achievements_status_date ON achievements (status, achieved_date DESC);

-- ============================================================================
-- 6. ANONYMOUS CONCERNS (OVIJOG) — STRICTLY ZERO IDENTITY COLUMNS
-- ============================================================================
CREATE TABLE IF NOT EXISTS complaints (
  tracking_code TEXT PRIMARY KEY,
  route TEXT NOT NULL CHECK (route IN ('society', 'advisor')),
  category TEXT NOT NULL,
  text TEXT NOT NULL CHECK (char_length(trim(text)) >= 10),
  status TEXT NOT NULL DEFAULT 'submitted'
    CHECK (status IN ('submitted', 'under_review', 'escalated', 'resolved', 'dismissed', 'forwarded')),
  response TEXT NOT NULL DEFAULT '',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_complaints_route_created ON complaints (route, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_complaints_status ON complaints (status);

-- ============================================================================
-- 7. MODERATION REPORTS
-- ============================================================================
CREATE TABLE IF NOT EXISTS reports (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  target_path TEXT NOT NULL,
  target_preview TEXT NOT NULL DEFAULT '',
  reason TEXT NOT NULL,
  reported_by UUID REFERENCES users(uid) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_reports_created ON reports (created_at DESC);

-- ============================================================================
-- 8. UPDATED_AT TRIGGERS
-- ============================================================================
CREATE OR REPLACE FUNCTION set_updated_at()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DO $$
DECLARE
  tbl TEXT;
BEGIN
  FOREACH tbl IN ARRAY ARRAY[
    'users', 'posts', 'connections', 'committee_members',
    'events', 'calendar_entries', 'achievements', 'complaints'
  ]
  LOOP
    EXECUTE format('DROP TRIGGER IF EXISTS trg_%I_updated_at ON %I', tbl, tbl);
    EXECUTE format(
      'CREATE TRIGGER trg_%I_updated_at BEFORE UPDATE ON %I FOR EACH ROW EXECUTE FUNCTION set_updated_at()',
      tbl, tbl
    );
  END LOOP;
END $$;
