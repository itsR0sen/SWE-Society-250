-- 010_membership_requests.sql
-- Forward-only migration: offline bank-payment membership requests reviewed by current GS

CREATE TABLE membership_requests (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  person_id UUID NOT NULL REFERENCES persons(id) ON DELETE CASCADE,
  bank_reference TEXT NOT NULL DEFAULT '',
  status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'approved', 'rejected')),
  reject_reason TEXT,
  reviewed_by_person_id UUID REFERENCES persons(id) ON DELETE SET NULL,
  reviewed_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE UNIQUE INDEX uq_membership_requests_pending_person
  ON membership_requests (person_id)
  WHERE status = 'pending';

CREATE INDEX idx_membership_requests_status_created
  ON membership_requests (status, created_at DESC, id DESC);
