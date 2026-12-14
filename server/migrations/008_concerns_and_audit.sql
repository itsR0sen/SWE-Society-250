-- 008_concerns_and_audit.sql
-- Forward-only migration: zero-PII concerns/concern_replies and audit_log

CREATE TABLE concerns (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tracking_hash TEXT NOT NULL UNIQUE,
  tracking_hint TEXT NOT NULL,
  route TEXT NOT NULL CHECK (route IN ('society', 'advisor')),
  category TEXT NOT NULL CHECK (char_length(trim(category)) > 0),
  text TEXT NOT NULL CHECK (char_length(trim(text)) >= 10 AND char_length(text) <= 2000),
  status TEXT NOT NULL DEFAULT 'submitted' CHECK (
    status IN ('submitted', 'under_review', 'escalated', 'resolved', 'dismissed', 'forwarded')
  ),
  escalated_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_concerns_route_status_created
  ON concerns (route, status, created_at DESC, id DESC);

CREATE TABLE concern_replies (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  concern_id UUID NOT NULL REFERENCES concerns(id) ON DELETE CASCADE,
  handler_role_label TEXT NOT NULL CHECK (
    handler_role_label IN ('General Secretary', 'Faculty Advisor')
  ),
  message TEXT NOT NULL CHECK (char_length(trim(message)) > 0 AND char_length(message) <= 2000),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_concern_replies_concern_created
  ON concern_replies (concern_id, created_at ASC);

CREATE TABLE audit_log (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  actor_person_id UUID REFERENCES persons(id) ON DELETE SET NULL,
  action TEXT NOT NULL,
  target_type TEXT NOT NULL,
  target_id TEXT NOT NULL,
  metadata JSONB NOT NULL DEFAULT '{}'::jsonb,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_audit_log_created ON audit_log (created_at DESC);
