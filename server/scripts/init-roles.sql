-- Idempotent least-privilege runtime role setup for PostgreSQL 16.
-- Safe to mount at /docker-entrypoint-initdb.d/01-init-roles.sql or execute via psql.

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'app_user') THEN
    CREATE ROLE app_user
      WITH LOGIN
      PASSWORD 'app_user_dev_password'
      NOSUPERUSER
      NOCREATEDB
      NOCREATEROLE
      NOREPLICATION;
  END IF;
END
$$;

REVOKE CREATE ON SCHEMA public FROM PUBLIC;
GRANT USAGE ON SCHEMA public TO app_user;
