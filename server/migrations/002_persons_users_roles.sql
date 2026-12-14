-- 002_persons_users_roles.sql
-- Forward-only migration: persons, users, person_roles, and advisor/faculty integrity triggers

CREATE TABLE persons (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  full_name TEXT NOT NULL CHECK (char_length(trim(full_name)) >= 2),
  kind TEXT NOT NULL CHECK (kind IN ('student', 'faculty', 'alumni')),
  email TEXT CHECK (
    email IS NULL
    OR (email = LOWER(email) AND position('+' IN email) = 0 AND email !~ '\s')
  ),
  reg_no TEXT CHECK (reg_no IS NULL OR reg_no ~ '^\d{10}$'),
  session TEXT,
  dept_code TEXT,
  designation TEXT NOT NULL DEFAULT '',
  company TEXT NOT NULL DEFAULT '',
  job_role TEXT NOT NULL DEFAULT '',
  location TEXT NOT NULL DEFAULT '',
  domain TEXT NOT NULL DEFAULT '',
  open_to_mentor BOOLEAN NOT NULL DEFAULT FALSE,
  bio TEXT NOT NULL DEFAULT '' CHECK (char_length(bio) <= 300),
  skills TEXT[] NOT NULL DEFAULT '{}' CHECK (cardinality(skills) <= 5),
  links JSONB NOT NULL DEFAULT '{}'::jsonb,
  photo_url TEXT NOT NULL DEFAULT '',
  created_by_person_id UUID REFERENCES persons(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CONSTRAINT chk_faculty_no_reg CHECK (kind <> 'faculty' OR (reg_no IS NULL AND session IS NULL))
);

CREATE UNIQUE INDEX uq_persons_email ON persons (email) WHERE email IS NOT NULL;
CREATE UNIQUE INDEX uq_persons_reg_no ON persons (reg_no) WHERE reg_no IS NOT NULL;
CREATE INDEX idx_persons_kind_session ON persons (kind, session);

ALTER TABLE app_settings
  ADD CONSTRAINT fk_app_settings_updated_by
  FOREIGN KEY (updated_by_person_id) REFERENCES persons(id) ON DELETE SET NULL;

CREATE TABLE users (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  person_id UUID NOT NULL UNIQUE REFERENCES persons(id) ON DELETE CASCADE,
  email TEXT NOT NULL UNIQUE CHECK (
    email = LOWER(email) AND position('+' IN email) = 0 AND email !~ '\s'
  ),
  password_hash TEXT NOT NULL,
  email_verified BOOLEAN NOT NULL DEFAULT FALSE,
  status TEXT NOT NULL DEFAULT 'unverified' CHECK (
    status IN ('unverified', 'pending_approval', 'active', 'suspended')
  ),
  onboarding_complete BOOLEAN NOT NULL DEFAULT FALSE,
  token_version INT NOT NULL DEFAULT 1,
  failed_login_attempts INT NOT NULL DEFAULT 0,
  locked_until TIMESTAMPTZ,
  approved_by_person_id UUID REFERENCES persons(id) ON DELETE SET NULL,
  approved_at TIMESTAMPTZ,
  last_sign_in_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_users_status ON users (status);

CREATE TABLE person_roles (
  person_id UUID NOT NULL REFERENCES persons(id) ON DELETE CASCADE,
  role TEXT NOT NULL CHECK (role IN ('admin', 'moderator', 'advisor')),
  granted_by_person_id UUID REFERENCES persons(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (person_id, role)
);

CREATE INDEX idx_person_roles_role ON person_roles (role);

CREATE OR REPLACE FUNCTION fn_person_roles_advisor_faculty()
RETURNS TRIGGER AS $$
BEGIN
  IF NEW.role = 'advisor' THEN
    IF NOT EXISTS (
      SELECT 1 FROM persons WHERE id = NEW.person_id AND kind = 'faculty'
    ) THEN
      RAISE EXCEPTION 'advisor role requires faculty person' USING ERRCODE = '23514';
    END IF;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_person_roles_advisor_faculty
  BEFORE INSERT OR UPDATE ON person_roles
  FOR EACH ROW
  EXECUTE FUNCTION fn_person_roles_advisor_faculty();

CREATE OR REPLACE FUNCTION fn_persons_kind_advisor_guard()
RETURNS TRIGGER AS $$
BEGIN
  IF NEW.kind <> 'faculty' AND OLD.kind = 'faculty' THEN
    IF EXISTS (
      SELECT 1 FROM person_roles WHERE person_id = NEW.id AND role = 'advisor'
    ) THEN
      RAISE EXCEPTION 'cannot change kind away from faculty while holding advisor role'
        USING ERRCODE = '23514';
    END IF;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_persons_kind_advisor_guard
  BEFORE UPDATE OF kind ON persons
  FOR EACH ROW
  EXECUTE FUNCTION fn_persons_kind_advisor_guard();
