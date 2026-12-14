-- 004_committee_and_handover.sql
-- Forward-only migration: committee_positions, committee_terms, committee_members, society_state, authority_transfers

CREATE TABLE committee_positions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  slug TEXT NOT NULL UNIQUE,
  title TEXT NOT NULL,
  group_name TEXT NOT NULL CHECK (group_name IN ('Leadership', 'Secretaries')),
  is_gs BOOLEAN NOT NULL DEFAULT FALSE,
  allow_multiple BOOLEAN NOT NULL DEFAULT FALSE,
  sort_order INT NOT NULL DEFAULT 99,
  default_responsibilities TEXT[] NOT NULL DEFAULT '{}'
);

CREATE UNIQUE INDEX uq_committee_positions_single_gs
  ON committee_positions (is_gs) WHERE is_gs = TRUE;

CREATE TABLE committee_terms (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name TEXT NOT NULL UNIQUE,
  session TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'draft' CHECK (status IN ('draft', 'active', 'archived')),
  starts_at DATE,
  ends_at DATE,
  activated_at TIMESTAMPTZ,
  archived_at TIMESTAMPTZ,
  created_by_person_id UUID REFERENCES persons(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE UNIQUE INDEX uq_committee_terms_single_active
  ON committee_terms (status) WHERE status = 'active';

CREATE TABLE committee_members (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  term_id UUID NOT NULL REFERENCES committee_terms(id) ON DELETE CASCADE,
  person_id UUID NOT NULL REFERENCES persons(id) ON DELETE RESTRICT,
  position_id UUID NOT NULL REFERENCES committee_positions(id) ON DELETE RESTRICT,
  role_title_override TEXT,
  responsibilities TEXT[] NOT NULL DEFAULT '{}',
  sort_order INT NOT NULL DEFAULT 99,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (term_id, person_id)
);

CREATE INDEX idx_committee_members_term_order
  ON committee_members (term_id, sort_order ASC, id ASC);

CREATE OR REPLACE FUNCTION fn_committee_members_position_uniqueness()
RETURNS TRIGGER AS $$
DECLARE
  v_allow_multiple BOOLEAN;
BEGIN
  SELECT allow_multiple INTO v_allow_multiple
  FROM committee_positions
  WHERE id = NEW.position_id;

  IF v_allow_multiple IS FALSE THEN
    IF EXISTS (
      SELECT 1 FROM committee_members
      WHERE term_id = NEW.term_id
        AND position_id = NEW.position_id
        AND id <> NEW.id
    ) THEN
      RAISE EXCEPTION 'position does not allow multiple holders in the same term'
        USING ERRCODE = '23505';
    END IF;
  END IF;

  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_committee_members_position_uniqueness
  BEFORE INSERT OR UPDATE ON committee_members
  FOR EACH ROW
  EXECUTE FUNCTION fn_committee_members_position_uniqueness();

CREATE TABLE society_state (
  id INT PRIMARY KEY DEFAULT 1 CHECK (id = 1),
  primary_admin_person_id UUID REFERENCES persons(id) ON DELETE RESTRICT,
  active_committee_term_id UUID REFERENCES committee_terms(id) ON DELETE SET NULL,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

INSERT INTO society_state (id) VALUES (1) ON CONFLICT (id) DO NOTHING;

CREATE TABLE authority_transfers (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  from_person_id UUID REFERENCES persons(id) ON DELETE RESTRICT,
  to_person_id UUID NOT NULL REFERENCES persons(id) ON DELETE RESTRICT,
  from_term_id UUID REFERENCES committee_terms(id) ON DELETE SET NULL,
  to_term_id UUID NOT NULL REFERENCES committee_terms(id) ON DELETE RESTRICT,
  keep_outgoing_as_admin BOOLEAN NOT NULL DEFAULT FALSE,
  transferred_by_person_id UUID NOT NULL REFERENCES persons(id) ON DELETE RESTRICT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
