import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import dotenv from 'dotenv';
import pg from 'pg';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const envPath = [
  path.resolve(__dirname, '../.env'),
  path.resolve(__dirname, '../../.env'),
  path.resolve(process.cwd(), '.env'),
].find((candidate) => fs.existsSync(candidate));

if (envPath) {
  dotenv.config({ path: envPath });
}

interface AppSettingsRow {
  student_email_domain: string;
  student_dept_code: string;
  min_session_year: number;
  roll_min: number;
  roll_max: number;
  faculty_email_domain: string;
  faculty_dept_codes: string[];
}

type ClassifiedAdminIdentity =
  | {
      kind: 'student';
      email: string;
      regNo: string;
      session: string;
      deptCode: null;
    }
  | {
      kind: 'faculty';
      email: string;
      regNo: null;
      session: null;
      deptCode: string;
    };

function escapeRegex(value: string): string {
  return value.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
}

function normalizeEmail(raw: string): string {
  const normalized = raw.normalize('NFC').trim().toLowerCase();
  if (!normalized || normalized.length > 254) {
    throw new Error('Email must be between 1 and 254 characters.');
  }
  if (/\s/.test(normalized)) {
    throw new Error('Email must not contain whitespace.');
  }
  if (normalized.includes('+')) {
    throw new Error('Email must not contain "+" subaddressing.');
  }
  return normalized;
}

function classifyGsEmail(rawEmail: string, settings: AppSettingsRow): ClassifiedAdminIdentity {
  const email = normalizeEmail(rawEmail);
  const currentYear = new Date().getUTCFullYear();

  const studentRegex = new RegExp(
    `^(?<year>\\d{4})(?<dept>\\d{3})(?<roll>\\d{3})@${escapeRegex(settings.student_email_domain.toLowerCase())}$`,
  );
  const studentMatch = studentRegex.exec(email);
  if (studentMatch?.groups) {
    const yearStr = studentMatch.groups.year ?? '';
    const deptStr = studentMatch.groups.dept ?? '';
    const rollStr = studentMatch.groups.roll ?? '';
    const year = Number.parseInt(yearStr, 10);
    const roll = Number.parseInt(rollStr, 10);

    if (deptStr !== settings.student_dept_code) {
      throw new Error(`Invalid student department code "${deptStr}"; expected "${settings.student_dept_code}".`);
    }
    if (year < settings.min_session_year || year > currentYear) {
      throw new Error(`Student session year ${year} is out of range (${settings.min_session_year}..${currentYear}).`);
    }
    if (roll < settings.roll_min || roll > settings.roll_max) {
      throw new Error(`Student roll ${roll} is out of range (${settings.roll_min}..${settings.roll_max}).`);
    }

    const session = `${year}-${String((year + 1) % 100).padStart(2, '0')}`;
    return {
      kind: 'student',
      email,
      regNo: `${yearStr}${deptStr}${rollStr}`,
      session,
      deptCode: null,
    };
  }

  const facultyRegex = new RegExp(
    `^(?<prefix>[a-z][a-z0-9._-]{1,39})-(?<dept>[a-z]{2,10})@${escapeRegex(settings.faculty_email_domain.toLowerCase())}$`,
  );
  const facultyMatch = facultyRegex.exec(email);
  if (facultyMatch?.groups) {
    const dept = (facultyMatch.groups.dept ?? '').toLowerCase();
    const allowedDepts = settings.faculty_dept_codes.map((d) => d.toLowerCase());
    if (!allowedDepts.includes(dept)) {
      throw new Error(`Faculty department code "${dept}" is not in allowed codes: ${allowedDepts.join(', ')}.`);
    }
    return {
      kind: 'faculty',
      email,
      regNo: null,
      session: null,
      deptCode: dept,
    };
  }

  throw new Error(
    `Bootstrap admin email "${email}" must be a valid SUST student (@${settings.student_email_domain}) or faculty (@${settings.faculty_email_domain}) email.`,
  );
}

function parseCliArgs(argv: string[]): { email: string; name: string } {
  let email = '';
  let name = '';

  for (let i = 0; i < argv.length; i += 1) {
    const arg = argv[i];
    if (!arg) continue;
    if (arg === '--email') {
      email = argv[i + 1] ?? '';
      i += 1;
    } else if (arg.startsWith('--email=')) {
      email = arg.slice('--email='.length);
    } else if (arg === '--name') {
      name = argv[i + 1] ?? '';
      i += 1;
    } else if (arg.startsWith('--name=')) {
      name = arg.slice('--name='.length);
    }
  }

  const normalizedName = name.normalize('NFC').trim();
  if (!email) {
    throw new Error('Missing required argument: --email <gs email>');
  }
  if (normalizedName.length < 2) {
    throw new Error('Missing or too short required argument: --name "<full name>" (min 2 chars)');
  }

  return { email, name: normalizedName };
}

export async function bootstrapAdmin(options: {
  email: string;
  name: string;
  databaseUrl?: string;
}): Promise<{ personId: string; email: string; kind: 'student' | 'faculty'; created: boolean }> {
  const conn = options.databaseUrl ?? process.env.MIGRATION_DATABASE_URL ?? process.env.DATABASE_URL;
  if (!conn) {
    throw new Error('MIGRATION_DATABASE_URL or DATABASE_URL must be set.');
  }

  const fullName = options.name.normalize('NFC').trim();
  if (fullName.length < 2) {
    throw new Error('Full name must be at least 2 characters.');
  }

  const pool = new pg.Pool({ connectionString: conn });
  const client = await pool.connect();

  try {
    await client.query('BEGIN');

    const settingsRes = await client.query<AppSettingsRow>(
      `SELECT student_email_domain, student_dept_code, min_session_year,
              roll_min, roll_max, faculty_email_domain, faculty_dept_codes
       FROM app_settings
       WHERE id = 1`,
    );
    const settings = settingsRes.rows[0];
    if (!settings) {
      throw new Error('app_settings (id=1) not found. Run migrations before bootstrap:admin.');
    }

    const identity = classifyGsEmail(options.email, settings);

    // Lock singleton society_state row
    await client.query(
      `INSERT INTO society_state (id) VALUES (1) ON CONFLICT (id) DO NOTHING`,
    );
    await client.query(`SELECT id FROM society_state WHERE id = 1 FOR UPDATE`);

    // Search existing person by email first, then reg_no for students
    let personRes = await client.query<{
      id: string;
      kind: string;
      email: string | null;
      reg_no: string | null;
    }>(
      `SELECT id, kind, email, reg_no FROM persons WHERE email = $1 FOR UPDATE`,
      [identity.email],
    );

    if (personRes.rows.length === 0 && identity.kind === 'student') {
      personRes = await client.query<{
        id: string;
        kind: string;
        email: string | null;
        reg_no: string | null;
      }>(
        `SELECT id, kind, email, reg_no FROM persons WHERE reg_no = $1 FOR UPDATE`,
        [identity.regNo],
      );
    }

    let personId: string;
    let created = false;

    const existing = personRes.rows[0];
    if (existing) {
      if (existing.email !== null && existing.email !== identity.email) {
        throw new Error(
          `Existing person (${existing.id}) matched by reg_no already has a different email (${existing.email}).`,
        );
      }
      if (existing.kind !== identity.kind) {
        throw new Error(
          `Existing person (${existing.id}) has kind "${existing.kind}", expected "${identity.kind}".`,
        );
      }

      await client.query(
        `UPDATE persons
         SET full_name = $1,
             email = COALESCE(email, $2),
             reg_no = COALESCE(reg_no, $3),
             session = COALESCE(session, $4),
             dept_code = COALESCE(dept_code, $5)
         WHERE id = $6`,
        [
          fullName,
          identity.email,
          identity.regNo,
          identity.session,
          identity.deptCode,
          existing.id,
        ],
      );
      personId = existing.id;

      // Ensure linked user (if present) stays aligned cleanly
      await client.query(
        `UPDATE users SET email = $1 WHERE person_id = $2 AND email <> $1`,
        [identity.email, personId],
      );
    } else {
      const insertRes = await client.query<{ id: string }>(
        `INSERT INTO persons (full_name, kind, email, reg_no, session, dept_code)
         VALUES ($1, $2, $3, $4, $5, $6)
         RETURNING id`,
        [
          fullName,
          identity.kind,
          identity.email,
          identity.regNo,
          identity.session,
          identity.deptCode,
        ],
      );
      const inserted = insertRes.rows[0];
      if (!inserted) {
        throw new Error('Failed to insert person row.');
      }
      personId = inserted.id;
      created = true;
    }

    await client.query(
      `INSERT INTO person_roles (person_id, role)
       VALUES ($1, 'admin')
       ON CONFLICT (person_id, role) DO NOTHING`,
      [personId],
    );

    await client.query(
      `UPDATE society_state
       SET primary_admin_person_id = $1, updated_at = NOW()
       WHERE id = 1`,
      [personId],
    );

    await client.query(
      `INSERT INTO audit_log (actor_person_id, action, target_type, target_id, metadata)
       VALUES ($1, 'bootstrap.admin', 'person', $2, $3::jsonb)`,
      [
        personId,
        personId,
        JSON.stringify({
          email: identity.email,
          kind: identity.kind,
          regNo: identity.regNo,
          session: identity.session,
          deptCode: identity.deptCode,
          created,
        }),
      ],
    );

    await client.query('COMMIT');
    return {
      personId,
      email: identity.email,
      kind: identity.kind,
      created,
    };
  } catch (err) {
    await client.query('ROLLBACK');
    throw err;
  } finally {
    client.release();
    await pool.end();
  }
}

const isCli =
  process.argv[1] !== undefined &&
  path.resolve(process.argv[1]) === fileURLToPath(import.meta.url);

if (isCli) {
  try {
    const args = parseCliArgs(process.argv.slice(2));
    bootstrapAdmin(args)
      .then((res) => {
        console.log(
          `[bootstrap:admin] Primary admin set: personId=${res.personId} email=${res.email} kind=${res.kind} (${res.created ? 'created' : 'updated'})`,
        );
      })
      .catch((err: unknown) => {
        console.error('[bootstrap:admin] Failed:', err instanceof Error ? err.message : err);
        process.exitCode = 1;
      });
  } catch (err: unknown) {
    console.error('[bootstrap:admin] Invalid arguments:', err instanceof Error ? err.message : err);
    process.exitCode = 1;
  }
}
