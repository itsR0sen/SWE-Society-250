-- 006_feed_connections_notifications.sql
-- Forward-only migration: posts, post_reactions, comments (single-level), reports, connections, notifications

CREATE TABLE posts (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  author_person_id UUID NOT NULL REFERENCES persons(id) ON DELETE CASCADE,
  as_society BOOLEAN NOT NULL DEFAULT FALSE,
  text TEXT NOT NULL CHECK (char_length(trim(text)) > 0),
  link_url TEXT,
  image_url TEXT,
  status TEXT NOT NULL DEFAULT 'pending' CHECK (
    status IN ('pending', 'live', 'rejected', 'needs_edit')
  ),
  reject_reason TEXT,
  pinned BOOLEAN NOT NULL DEFAULT FALSE,
  moderated_by_person_id UUID REFERENCES persons(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_posts_status_pinned_created
  ON posts (status, pinned DESC, created_at DESC, id DESC);
CREATE INDEX idx_posts_author_created
  ON posts (author_person_id, created_at DESC, id DESC);

CREATE TABLE post_reactions (
  post_id UUID NOT NULL REFERENCES posts(id) ON DELETE CASCADE,
  person_id UUID NOT NULL REFERENCES persons(id) ON DELETE CASCADE,
  type TEXT NOT NULL CHECK (type IN ('like', 'celebrate', 'insightful')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (post_id, person_id)
);

CREATE TABLE comments (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  post_id UUID NOT NULL REFERENCES posts(id) ON DELETE CASCADE,
  author_person_id UUID NOT NULL REFERENCES persons(id) ON DELETE CASCADE,
  parent_id UUID REFERENCES comments(id) ON DELETE CASCADE,
  text TEXT NOT NULL CHECK (char_length(trim(text)) > 0),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_comments_post_created ON comments (post_id, created_at ASC, id ASC);

CREATE OR REPLACE FUNCTION fn_comments_single_level()
RETURNS TRIGGER AS $$
DECLARE
  v_parent_post_id UUID;
  v_parent_parent_id UUID;
BEGIN
  IF NEW.parent_id IS NOT NULL THEN
    SELECT post_id, parent_id INTO v_parent_post_id, v_parent_parent_id
    FROM comments
    WHERE id = NEW.parent_id;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'parent comment not found' USING ERRCODE = '23503';
    END IF;
    IF v_parent_post_id <> NEW.post_id THEN
      RAISE EXCEPTION 'parent comment belongs to a different post' USING ERRCODE = '23514';
    END IF;
    IF v_parent_parent_id IS NOT NULL THEN
      RAISE EXCEPTION 'comments only allow single-level nesting' USING ERRCODE = '23514';
    END IF;
  END IF;

  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_comments_single_level
  BEFORE INSERT ON comments
  FOR EACH ROW
  EXECUTE FUNCTION fn_comments_single_level();

CREATE TABLE reports (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  target_type TEXT NOT NULL CHECK (target_type IN ('post', 'comment', 'person')),
  target_id UUID NOT NULL,
  target_preview TEXT NOT NULL DEFAULT '',
  reason TEXT NOT NULL CHECK (char_length(trim(reason)) > 0),
  reported_by_person_id UUID REFERENCES persons(id) ON DELETE SET NULL,
  status TEXT NOT NULL DEFAULT 'open' CHECK (status IN ('open', 'resolved', 'dismissed')),
  resolved_by_person_id UUID REFERENCES persons(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE UNIQUE INDEX uq_reports_open_per_reporter
  ON reports (reported_by_person_id, target_type, target_id)
  WHERE status = 'open';
CREATE INDEX idx_reports_status_created
  ON reports (status, created_at DESC, id DESC);

CREATE TABLE connections (
  pair_id TEXT PRIMARY KEY,
  from_person_id UUID NOT NULL REFERENCES persons(id) ON DELETE CASCADE,
  to_person_id UUID NOT NULL REFERENCES persons(id) ON DELETE CASCADE,
  status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'accepted')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CHECK (from_person_id <> to_person_id)
);

CREATE INDEX idx_connections_from_status ON connections (from_person_id, status);
CREATE INDEX idx_connections_to_status ON connections (to_person_id, status);

CREATE TABLE notifications (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  recipient_person_id UUID NOT NULL REFERENCES persons(id) ON DELETE CASCADE,
  type TEXT NOT NULL,
  title TEXT NOT NULL,
  body TEXT NOT NULL DEFAULT '',
  entity_type TEXT,
  entity_id UUID,
  read_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_notifications_recipient_created
  ON notifications (recipient_person_id, created_at DESC, id DESC);
