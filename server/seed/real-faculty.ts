import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import dotenv from 'dotenv';
import pg from 'pg';
import argon2 from 'argon2';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const envPath = [
  path.resolve(__dirname, '../.env'),
  path.resolve(__dirname, '../../.env'),
  path.resolve(process.cwd(), '.env'),
].find((candidate) => fs.existsSync(candidate));

if (envPath) {
  dotenv.config({ path: envPath });
}

const SUST_BASE = 'https://alpha.sust.edu';

interface RealFacultySeed {
  fullName: string;
  designation: string;
  email: string;
  photoUrl: string;
  bio: string;
  skills: string[];
  isAdvisor?: boolean;
}

// Scraped directly from https://alpha.sust.edu/institute/iict/faculty
const REAL_IICT_FACULTY: readonly RealFacultySeed[] = [
  {
    fullName: 'Dr. Mohammad Reza Selim',
    designation: 'Director & Professor, IICT, SUST',
    email: 'selim@sust.edu',
    photoUrl: `${SUST_BASE}/storage/users/photos/sust-520-64cf90d1.png`,
    bio: 'Director of IICT, SUST and President of the 7th Executive Committee, SUST SWE Society.',
    skills: ['Algorithms', 'Software Engineering', 'Distributed Systems', 'Academia'],
    isAdvisor: true,
  },
  {
    fullName: 'Dr. Ahsan Habib',
    designation: 'Associate Professor, IICT, SUST',
    email: 'ahabib-iict@sust.edu',
    photoUrl: `${SUST_BASE}/storage/users/photos/sust-778-63046c80.png`,
    bio: 'Associate Professor at the Institute of Information and Communication Technology (IICT), SUST.',
    skills: ['Machine Learning', 'Data Science', 'Software Engineering', 'Research'],
  },
  {
    fullName: 'Ms Sayma Sultana Chowdhury',
    designation: 'Assistant Professor, IICT, SUST',
    email: 'sayma-iict@sust.edu',
    photoUrl: `${SUST_BASE}/storage/users/photos/sust-779-d90d227b.png`,
    bio: 'Assistant Professor at IICT, SUST mentoring Software Engineering students in research and system design.',
    skills: ['Software Engineering', 'Requirements Engineering', 'HCI', 'Research'],
  },
  {
    fullName: 'Asif Mohammed Samir',
    designation: 'Assistant Professor, IICT, SUST',
    email: 'asifsamir-iict@sust.edu',
    photoUrl: `${SUST_BASE}/storage/institute-items/x8vva75Ak4q7yZdOgGgl86tGc9iDfSqy6wMtByJz.jpg`,
    bio: 'Assistant Professor at IICT, SUST teaching software engineering and computer systems.',
    skills: ['Software Architecture', 'Cloud Systems', 'Databases', 'Research'],
  },
  {
    fullName: 'Quazi Ishtiaque Mahmud',
    designation: 'Assistant Professor, IICT, SUST',
    email: 'mahmud-iict@sust.edu',
    photoUrl: `${SUST_BASE}/storage/faculty/photos/9ugDocrUskEoEiLrSLaIxvk6x9jKlXuPmOuzFR6x.jpg`,
    bio: 'Assistant Professor at IICT, SUST working on software engineering and intelligent systems.',
    skills: ['Software Testing', 'AI', 'System Design', 'Research'],
  },
  {
    fullName: 'Fazle Mohammed Tawsif',
    designation: 'Assistant Professor, IICT, SUST',
    email: 'tawsif-iict@sust.edu',
    photoUrl: `${SUST_BASE}/storage/faculty/photos/xGFVF2hfxKSHZVywtJoeg3bTG2Qs7uC9FBT2TYL5.jpg`,
    bio: 'Assistant Professor at IICT, SUST focused on software engineering, algorithms, and applied computing.',
    skills: ['Algorithms', 'Software Engineering', 'Machine Learning', 'Research'],
  },
  {
    fullName: 'Mohammed Raihan Ullah',
    designation: 'Lecturer, IICT, SUST',
    email: 'raihan-iict@sust.edu',
    photoUrl: `${SUST_BASE}/storage/faculty/photos/fsEhxPfAUTHsRMgs14w1ZmU9iiA6Xc8AHC7AOiim.jpg`,
    bio: 'Lecturer at IICT, SUST teaching undergraduate Software Engineering courses.',
    skills: ['Software Engineering', 'Backend Systems', 'Web Development', 'Teaching'],
  },
  {
    fullName: 'Partha Protim Paul',
    designation: 'Lecturer, IICT, SUST',
    email: 'partha-iict@sust.edu',
    photoUrl: `${SUST_BASE}/storage/faculty/photos/MHjYKhsT3WAVGC3czAA4R9PwXfayu21tLBU5KjJG.jpg`,
    bio: 'Lecturer at IICT, SUST guiding SWE students in software design and engineering projects.',
    skills: ['Software Design', 'Distributed Systems', 'Algorithms', 'Teaching'],
  },
  {
    fullName: 'Mahfuzur Rahman Emon',
    designation: 'Lecturer, IICT, SUST',
    email: 'emon-iict@sust.edu',
    photoUrl: `${SUST_BASE}/storage/faculty/photos/bPv1n8eMgklI6SKssUFbPeaSdAiD4XVyt3Y3blll.jpg`,
    bio: 'Lecturer at IICT, SUST and former General Secretary (3rd EC) & Treasurer (5th & 6th EC), SUST SWE Society.',
    skills: ['Software Engineering', 'Mobile & Web', 'Competitive Programming', 'Mentoring'],
  },
  {
    fullName: 'Fazle Rabbi Rakib',
    designation: 'Lecturer, IICT, SUST',
    email: 'rakib-iict@sust.edu',
    photoUrl: `${SUST_BASE}/storage/users/photos/sust-790-436465b5.png`,
    bio: 'Lecturer at IICT, SUST and Treasurer of the 7th Executive Committee, SUST SWE Society.',
    skills: ['Software Engineering', 'Cybersecurity', 'Backend Systems', 'Mentoring'],
    isAdvisor: true,
  },
];

const DUMMY_FACULTY_EMAILS = [
  'mhasan-swe@sust.edu',
  'sferdous-swe@sust.edu',
  'frabbi-swe@sust.edu',
  'nabila-swe@sust.edu',
  'rkarim-swe@sust.edu',
  'ssultana-swe@sust.edu',
];

async function seedRealFaculty(): Promise<void> {
  const conn = process.env.MIGRATION_DATABASE_URL ?? process.env.DATABASE_URL;
  if (!conn) {
    throw new Error('DATABASE_URL must be set.');
  }

  const pool = new pg.Pool({ connectionString: conn });
  const client = await pool.connect();

  try {
    await client.query('BEGIN');

    // 1. Upsert all 10 official IICT faculty members
    let selimId: string | null = null;

    for (const f of REAL_IICT_FACULTY) {
      const email = f.email.toLowerCase();
      const existing = await client.query<{ id: string }>(
        `SELECT id FROM persons WHERE email = $1 OR LOWER(full_name) = LOWER($2) LIMIT 1`,
        [email, f.fullName],
      );

      let personId: string;
      if (existing.rows.length > 0) {
        personId = existing.rows[0]!.id;
        await client.query(
          `UPDATE persons
           SET full_name = $2,
               kind = 'faculty',
               email = $3,
               reg_no = NULL,
               session = NULL,
               dept_code = 'iict',
               designation = $4,
               company = 'Shahjalal University of Science & Technology',
               job_role = $4,
               location = 'Sylhet, Bangladesh',
               domain = 'Academia',
               open_to_mentor = TRUE,
               bio = $5,
               skills = $6,
               photo_url = $7,
               updated_at = NOW()
           WHERE id = $1`,
          [personId, f.fullName, email, f.designation, f.bio, f.skills, f.photoUrl],
        );
      } else {
        const ins = await client.query<{ id: string }>(
          `INSERT INTO persons (
             full_name, kind, email, reg_no, session, dept_code,
             designation, company, job_role, location, domain,
             open_to_mentor, bio, skills, photo_url
           ) VALUES (
             $1, 'faculty', $2, NULL, NULL, 'iict',
             $3, 'Shahjalal University of Science & Technology', $3, 'Sylhet, Bangladesh', 'Academia',
             TRUE, $4, $5, $6
           )
           RETURNING id`,
          [f.fullName, email, f.designation, f.bio, f.skills, f.photoUrl],
        );
        personId = ins.rows[0]!.id;
      }

      if (email === 'selim@sust.edu') {
        selimId = personId;
      }

      // Ensure active login account (password = email prefix before @; keeps existing password if already registered)
      const userRes = await client.query<{ id: string }>(
        `SELECT id FROM users WHERE person_id = $1 OR email = $2`,
        [personId, email],
      );
      if (userRes.rows.length === 0) {
        const prefix = email.slice(0, email.indexOf('@'));
        const passwordHash = await argon2.hash(prefix, {
          type: argon2.argon2id,
          memoryCost: 19456,
          timeCost: 2,
          parallelism: 1,
        });
        await client.query(
          `INSERT INTO users (
             person_id, email, password_hash, email_verified, status, onboarding_complete, approved_at
           ) VALUES ($1, $2, $3, TRUE, 'active', TRUE, NOW())
           ON CONFLICT (email) DO NOTHING`,
          [personId, email, passwordHash],
        );
      }

      if (f.isAdvisor) {
        await client.query(
          `INSERT INTO person_roles (person_id, role) VALUES ($1, 'advisor') ON CONFLICT DO NOTHING`,
          [personId],
        );
      }
    }

    // 2. Reassign any events/calendar/posts from dummy faculty to Dr. Mohammad Reza Selim before deleting dummy faculty
    if (selimId) {
      await client.query(
        `UPDATE events SET created_by_person_id = $1
         WHERE created_by_person_id IN (SELECT id FROM persons WHERE email = ANY($2::text[]))`,
        [selimId, DUMMY_FACULTY_EMAILS],
      );
      await client.query(
        `UPDATE calendar_entries SET created_by_person_id = $1
         WHERE created_by_person_id IN (SELECT id FROM persons WHERE email = ANY($2::text[]))`,
        [selimId, DUMMY_FACULTY_EMAILS],
      );
    }

    // 3. Remove dummy faculty not referenced by committee_members
    await client.query(
      `DELETE FROM persons p
       WHERE p.email = ANY($1::text[])
         AND NOT EXISTS (SELECT 1 FROM committee_members cm WHERE cm.person_id = p.id)`,
      [DUMMY_FACULTY_EMAILS],
    );

    await client.query('COMMIT');
    console.log(
      `[seed:faculty] Seeded ${REAL_IICT_FACULTY.length} official IICT faculty members (with official photos) and cleaned up dummy faculty.`,
    );
  } catch (err) {
    await client.query('ROLLBACK');
    throw err;
  } finally {
    client.release();
    await pool.end();
  }
}

seedRealFaculty().catch((err: unknown) => {
  console.error('[seed:faculty] Failed:', err instanceof Error ? err.message : err);
  process.exitCode = 1;
});
