-- 001_extensions_and_settings.sql
-- Forward-only migration: extensions and singleton app_settings (id = 1)

CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE TABLE app_settings (
  id INT PRIMARY KEY DEFAULT 1 CHECK (id = 1),
  student_email_domain TEXT NOT NULL DEFAULT 'student.sust.edu',
  student_dept_code TEXT NOT NULL DEFAULT '831',
  min_session_year INT NOT NULL DEFAULT 2016 CHECK (min_session_year >= 2000),
  roll_min INT NOT NULL DEFAULT 1 CHECK (roll_min >= 1),
  roll_max INT NOT NULL DEFAULT 999 CHECK (roll_max >= roll_min AND roll_max <= 999),
  faculty_email_domain TEXT NOT NULL DEFAULT 'sust.edu',
  faculty_dept_codes TEXT[] NOT NULL DEFAULT ARRAY['swe', 'iict', 'cse'],
  membership_fee_bdt INT NOT NULL DEFAULT 1000 CHECK (membership_fee_bdt > 0),
  concern_overdue_days INT NOT NULL DEFAULT 7 CHECK (concern_overdue_days >= 1),
  updated_by_person_id UUID,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

INSERT INTO app_settings (id) VALUES (1) ON CONFLICT (id) DO NOTHING;
