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
      'Faculty head leading the executive committee and representing SUST SWE Society',
      'Approves annual budget, flagship events, and external partnerships',
      'Oversees smooth committee handover at the end of the term',
    ],
  },
  {
    slug: 'treasurer',
    title: 'Treasurer',
    groupName: 'Leadership',
    isGs: false,
    allowMultiple: false,
    sortOrder: 2,
    defaultResponsibilities: [
      'Faculty treasurer overseeing society accounts and event expense ledgers',
      'Verifies membership fee records and annual financial transparency reports',
    ],
  },
  {
    slug: 'vp',
    title: 'Vice President',
    groupName: 'Leadership',
    isGs: false,
    allowMultiple: false,
    sortOrder: 3,
    defaultResponsibilities: [
      'Supports the President in society leadership and student representation',
      'Coordinates cross-committee initiatives and event oversight',
    ],
  },
  {
    slug: 'gs',
    title: 'General Secretary',
    groupName: 'Leadership',
    isGs: true,
    allowMultiple: false,
    sortOrder: 4,
    defaultResponsibilities: [
      'Runs committee meetings and tracks official action items',
      'Handles official notices, room bookings, and department correspondence',
      'Manages admin appointments, committee handover, and society-route concerns',
    ],
  },
  {
    slug: 'joint_gs',
    title: 'Assistant General Secretary',
    groupName: 'Leadership',
    isGs: false,
    allowMultiple: false,
    sortOrder: 5,
    defaultResponsibilities: [
      'Assists the General Secretary with daily society operations and documentation',
      'Coordinates communications across batches and sub-committees',
    ],
  },
  {
    slug: 'organizing_sec',
    title: 'Organizing Secretary',
    groupName: 'Secretaries',
    isGs: false,
    allowMultiple: false,
    sortOrder: 10,
    defaultResponsibilities: [
      'Coordinates venue setup, volunteers, and logistics for department events',
      'Manages alumni meetups and orientation sessions for new batches',
    ],
  },
  {
    slug: 'asst_organizing_sec',
    title: 'Assistant Organizing Secretary',
    groupName: 'Secretaries',
    isGs: false,
    allowMultiple: false,
    sortOrder: 11,
    defaultResponsibilities: [
      'Supports the Organizing Secretary with event logistics and volunteer teams',
    ],
  },
  {
    slug: 'sports_sec',
    title: 'Sports Secretary',
    groupName: 'Secretaries',
    isGs: false,
    allowMultiple: false,
    sortOrder: 12,
    defaultResponsibilities: [
      'Organizes inter-batch and intra-department sports tournaments',
      'Coordinates equipment and team registrations for university sports events',
    ],
  },
  {
    slug: 'asst_sports_sec',
    title: 'Assistant Sports Secretary',
    groupName: 'Secretaries',
    isGs: false,
    allowMultiple: false,
    sortOrder: 13,
    defaultResponsibilities: [
      'Assists the Sports Secretary with tournament scheduling and equipment',
    ],
  },
  {
    slug: 'publication_sec',
    title: 'Publication Secretary',
    groupName: 'Secretaries',
    isGs: false,
    allowMultiple: false,
    sortOrder: 14,
    defaultResponsibilities: [
      'Manages society publications, digital announcements, and event recaps',
      'Publishes achievement highlights and department newsletters',
    ],
  },
  {
    slug: 'asst_publication_sec',
    title: 'Assistant Publication Secretary',
    groupName: 'Secretaries',
    isGs: false,
    allowMultiple: false,
    sortOrder: 15,
    defaultResponsibilities: [
      'Supports the Publication Secretary with content writing, design, and recaps',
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
      'Represents their batch on the executive committee (2 per batch, 8 total)',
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

  // Remove obsolete unreferenced positions not in the official society structure
  await client.query(
    `DELETE FROM committee_positions cp
     WHERE cp.slug IN ('office_sec', 'cultural_sec')
       AND NOT EXISTS (SELECT 1 FROM committee_members cm WHERE cm.position_id = cp.id)`,
  );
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
