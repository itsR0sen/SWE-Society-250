-- 005_memberships_and_payments.sql
-- Forward-only migration: member_code_seq, memberships, membership_payments

CREATE SEQUENCE IF NOT EXISTS member_code_seq START WITH 1 INCREMENT BY 1;

CREATE TABLE memberships (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  person_id UUID NOT NULL UNIQUE REFERENCES persons(id) ON DELETE CASCADE,
  member_code TEXT NOT NULL UNIQUE,
  status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'expired', 'revoked')),
  paid_until DATE,
  granted_by_person_id UUID REFERENCES persons(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_memberships_status ON memberships (status);

CREATE TABLE membership_payments (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  membership_id UUID NOT NULL REFERENCES memberships(id) ON DELETE CASCADE,
  person_id UUID NOT NULL REFERENCES persons(id) ON DELETE CASCADE,
  amount_bdt INT NOT NULL DEFAULT 1000 CHECK (amount_bdt > 0),
  payment_method TEXT NOT NULL DEFAULT 'cash' CHECK (
    payment_method IN ('cash', 'bkash', 'nagad', 'bank', 'other')
  ),
  reference TEXT NOT NULL DEFAULT '',
  recorded_by_person_id UUID REFERENCES persons(id) ON DELETE SET NULL,
  paid_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_membership_payments_person_paid
  ON membership_payments (person_id, paid_at DESC);
