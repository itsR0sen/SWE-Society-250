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

interface PositionSeed {
  slug: string;
  title: string;
  groupName: 'Leadership' | 'Secretaries';
  isGs: boolean;
  allowMultiple: boolean;
  sortOrder: number;
  defaultResponsibilities: string[];
}

export const COMMITTEE_POSITIONS_SEED: readonly PositionSeed[] = [
  {
    slug: 'president',
    title: 'President',
    groupName: 'Leadership',
    isGs: false,
    allowMultiple: false,
    sortOrder: 1,
    defaultResponsibilities: [
      'Leads the executive committee and represents SUST SWE Society',
      'Approves annual budget, flagship events, and external partnerships',
      'Oversees smooth committee handover at the end of the term',
    ],
  },
  {
    slug: 'vp',
    title: 'Vice President',
    groupName: 'Leadership',
    isGs: false,
    allowMultiple: true,
    sortOrder: 2,
    defaultResponsibilities: [
      'Supports the President in society leadership and external representation',
      'Coordinates cross-committee initiatives and event oversight',
    ],
  },
  {
    slug: 'gs',
    title: 'General Secretary',
    groupName: 'Leadership',
    isGs: true,
    allowMultiple: false,
    sortOrder: 3,
    defaultResponsibilities: [
      'Runs committee meetings and tracks official action items',
      'Handles official notices, room bookings, and department correspondence',
      'Reviews society-route anonymous concerns and coordinates escalation',
    ],
  },
  {
    slug: 'joint_gs',
    title: 'Joint General Secretary',
    groupName: 'Leadership',
    isGs: false,
    allowMultiple: true,
    sortOrder: 4,
    defaultResponsibilities: [
      'Assists the General Secretary with daily society operations and documentation',
      'Coordinates communications across batches and sub-committees',
    ],
  },
  {
    slug: 'treasurer',
    title: 'Treasurer',
    groupName: 'Leadership',
    isGs: false,
    allowMultiple: false,
    sortOrder: 5,
    defaultResponsibilities: [
      'Verifies membership fee payments and updates member records',
      'Maintains society accounts and event expense ledgers',
      'Publishes semester financial summary for transparency',
    ],
  },
  {
    slug: 'organizing_sec',
    title: 'Organizing Secretary',
    groupName: 'Secretaries',
    isGs: false,
    allowMultiple: true,
    sortOrder: 10,
    defaultResponsibilities: [
      'Coordinates venue setup, volunteers, and logistics for events',
      'Manages alumni meetups and orientation sessions for new batches',
    ],
  },
  {
    slug: 'office_sec',
    title: 'Office Secretary',
    groupName: 'Secretaries',
    isGs: false,
    allowMultiple: false,
    sortOrder: 11,
    defaultResponsibilities: [
      'Maintains official society records, meeting minutes, and archives',
      'Manages society office inventory and correspondence logs',
    ],
  },
  {
    slug: 'publication_sec',
    title: 'Tech & Publication Secretary',
    groupName: 'Secretaries',
    isGs: false,
    allowMultiple: true,
    sortOrder: 12,
    defaultResponsibilities: [
      'Maintains society digital platforms and moderates feed posts',
      'Organizes workshops, coding contests, and hackathon logistics',
      'Publishes achievement highlights and event recaps',
    ],
  },
  {
    slug: 'sports_sec',
    title: 'Sports Secretary',
    groupName: 'Secretaries',
    isGs: false,
    allowMultiple: true,
    sortOrder: 13,
    defaultResponsibilities: [
      'Organizes inter-batch and intra-department sports tournaments',
      'Coordinates equipment and team registrations for university sports events',
    ],
  },
  {
    slug: 'cultural_sec',
    title: 'Cultural Secretary',
    groupName: 'Secretaries',
    isGs: false,
    allowMultiple: true,
    sortOrder: 14,
    defaultResponsibilities: [
      'Plans cultural programs, annual picnics, and batch farewell events',
      'Coordinates student performers and stage logistics',
    ],
  },
  {
    slug: 'exec_member',
    title: 'Executive Member',
    groupName: 'Secretaries',
    isGs: false,
    allowMultiple: true,
    sortOrder: 20,
    defaultResponsibilities: [
      'Supports executive committee initiatives and batch outreach',
      'Assists secretaries with event coordination and member engagement',
    ],
  },
];

export async function seedWithClient(client: pg.PoolClient): Promise<void> {
  await client.query(
    `INSERT INTO app_settings (id) VALUES (1) ON CONFLICT (id) DO NOTHING`,
  );

  await client.query(
    `INSERT INTO society_state (id) VALUES (1) ON CONFLICT (id) DO NOTHING`,
  );

  for (const pos of COMMITTEE_POSITIONS_SEED) {
    await client.query(
      `INSERT INTO committee_positions (
         slug, title, group_name, is_gs, allow_multiple, sort_order, default_responsibilities
       ) VALUES ($1, $2, $3, $4, $5, $6, $7)
       ON CONFLICT (slug) DO UPDATE SET
         title = EXCLUDED.title,
         group_name = EXCLUDED.group_name,
         is_gs = EXCLUDED.is_gs,
         allow_multiple = EXCLUDED.allow_multiple,
         sort_order = EXCLUDED.sort_order,
         default_responsibilities = EXCLUDED.default_responsibilities`,
      [
        pos.slug,
        pos.title,
        pos.groupName,
        pos.isGs,
        pos.allowMultiple,
        pos.sortOrder,
        pos.defaultResponsibilities,
      ],
    );
  }
}

export async function seedDatabase(databaseUrl?: string): Promise<void> {
  const conn = databaseUrl ?? process.env.MIGRATION_DATABASE_URL ?? process.env.DATABASE_URL;
  if (!conn) {
    throw new Error('MIGRATION_DATABASE_URL or DATABASE_URL must be set to run seed.');
  }

  const pool = new pg.Pool({ connectionString: conn });
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    await seedWithClient(client);
    await client.query('COMMIT');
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
  seedDatabase()
    .then(() => {
      console.log(
        `[seed] Seeded app_settings defaults and ${COMMITTEE_POSITIONS_SEED.length} committee_positions idempotently.`,
      );
    })
    .catch((err: unknown) => {
      console.error('[seed] Failed:', err instanceof Error ? err.message : err);
      process.exitCode = 1;
    });
}
