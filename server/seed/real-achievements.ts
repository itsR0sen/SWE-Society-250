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

const SITE_BASE = 'http://3.80.77.251/';

interface RealAchievementSeed {
  title: string;
  people: string;
  category: 'contest' | 'research' | 'job' | 'hackathon' | 'scholarship';
  achievedDate: string; // YYYY-MM-DD
  description: string;
  imageUrl: string;
  featured?: boolean;
}

// Scraped directly from http://3.80.77.251/api/achievements
const REAL_ACHIEVEMENTS: readonly RealAchievementSeed[] = [
  {
    title: 'NASA Space Apps Challenge 2026 — Sylhet Regional Champions',
    people: 'Team Protikriti (Shaeakh Ahmed Chowdhury & Team)',
    category: 'hackathon',
    achievedDate: '2026-10-05',
    description:
      "Shaeakh Ahmed Chowdhury (SUST SWE '20) and Team Protikriti emerged as Sylhet Regional Champions at the NASA Space Apps Challenge 2026.",
    imageUrl: `${SITE_BASE}images/achievements/ach-45.jpg`,
    featured: true,
  },
  {
    title: 'Inter University AI Builders Hackathon 2026 — Champions',
    people: 'Team Quad Cortex (Md. Yak Safu, Junayed Siddique, Ashraful Islam, Ayman Chowdhury)',
    category: 'hackathon',
    achievedDate: '2026-06-15',
    description:
      'Team Quad Cortex from the Department of SWE, IICT, SUST emerged as Champions at the Inter University AI Builders Hackathon 2026 organized by Metropolitan University, winning a BDT 20,000 prize.',
    imageUrl: `${SITE_BASE}images/achievements/ach-44.jpg`,
  },
  {
    title: 'BFMC 2026: Bosch Future Mobility Challenge — Semifinalists (Romania)',
    people: 'SUST Autodrive (Tamzid Babul, Md Redwan Hasan, Abul Bashar Raz, Ehsanul Karim Aslam, Nayeem Islam Shanto)',
    category: 'research',
    achievedDate: '2026-05-10',
    description:
      'SUST Autodrive reached the semifinals of BFMC 2026 in Romania, proudly representing Bangladesh in autonomous driving and robotics.',
    imageUrl: `${SITE_BASE}images/achievements/ach-02.jpg`,
  },
  {
    title: 'Vivasoft AI Hackathon 2025 — Runner Up',
    people: 'Team Define Coders',
    category: 'hackathon',
    achievedDate: '2025-08-20',
    description:
      'Define Coders finished as Runner Up at the Vivasoft AI Hackathon 2025 and took home the BDT 1,00,000 prize.',
    imageUrl: `${SITE_BASE}images/achievements/ach-03.jpg`,
  },
  {
    title: 'Code Samurai 2024: Inter-University Hackathon — Champions',
    people: 'Team Define Coders',
    category: 'hackathon',
    achievedDate: '2024-05-18',
    description:
      'Define Coders won the national championship at Code Samurai 2024 Inter-University Hackathon.',
    imageUrl: `${SITE_BASE}images/achievements/ach-12.jpg`,
  },
  {
    title: 'University Innovation Hub Program (SUST IC2) — Innovation Grant',
    people: 'Team Bit Hack',
    category: 'scholarship',
    achievedDate: '2024-10-17',
    description:
      'Team Bit Hack received a BDT 50,000 innovation grant under the University Innovation Hub Program (SUST IC2).',
    imageUrl: `${SITE_BASE}images/achievements/ach-07.jpg`,
  },
  {
    title: 'University Innovation Hub Program (SUST IC2) — Green Tech Grant',
    people: 'Team Green Geek Squad',
    category: 'scholarship',
    achievedDate: '2024-10-17',
    description:
      'Team Green Geek Squad received a BDT 40,000 grant under the University Innovation Hub Program (SUST IC2).',
    imageUrl: `${SITE_BASE}images/achievements/ach-08.jpg`,
  },
  {
    title: 'ML Olympiad 2024 — 1st Runner Up',
    people: 'Team HabiJabi',
    category: 'research',
    achievedDate: '2024-04-12',
    description:
      'Team HabiJabi won the 1st Runner Up position at ML Olympiad 2024, organized by the TensorFlow User Group North Bengal.',
    imageUrl: `${SITE_BASE}images/achievements/ach-11.jpg`,
  },
  {
    title: 'Inter-University Programming Contest (SUST CSE Carnival 2024) — 4th Place',
    people: 'SUST SWE Competitive Programming Team',
    category: 'contest',
    achievedDate: '2024-02-17',
    description:
      'Secured 4th position in the Inter-University Programming Contest at SUST CSE Carnival 2024 and won BDT 15,000.',
    imageUrl: `${SITE_BASE}images/achievements/ach-15.jpg`,
  },
  {
    title: 'DL Enigma 1.0 (SUST CSE Carnival 2024) — SUST Rising Team',
    people: 'Team SUST_Nameless',
    category: 'research',
    achievedDate: '2024-02-17',
    description:
      'SUST_Nameless won the SUST Rising Team award at DL Enigma 1.0, organized with eGeneration, and received BDT 15,000.',
    imageUrl: `${SITE_BASE}images/achievements/ach-16.jpg`,
  },
  {
    title: 'Hackathon, SUST CSE Carnival 2024 — 1st Runner Up',
    people: 'SUST Define Coders',
    category: 'hackathon',
    achievedDate: '2024-02-17',
    description:
      'SUST Define Coders took 1st Runners-up in the 24-hour hackathon at SUST CSE Carnival 2024 and won BDT 25,000.',
    imageUrl: `${SITE_BASE}images/achievements/ach-14.jpg`,
  },
  {
    title: 'Ideathon, MU CSE Fest 2024 — Champions',
    people: 'Team BIT HACK',
    category: 'contest',
    achievedDate: '2024-03-10',
    description:
      'BIT HACK won the championship in the Ideathon at Metropolitan University CSE Fest 2024.',
    imageUrl: `${SITE_BASE}images/achievements/ach-06.jpg`,
  },
];

async function seedRealAchievements(): Promise<void> {
  const conn = process.env.MIGRATION_DATABASE_URL ?? process.env.DATABASE_URL;
  if (!conn) {
    throw new Error('DATABASE_URL must be set.');
  }

  const pool = new pg.Pool({ connectionString: conn });
  const client = await pool.connect();

  try {
    await client.query('BEGIN');

    const gsRes = await client.query<{ primary_admin_person_id: string | null }>(
      `SELECT primary_admin_person_id FROM society_state WHERE id = 1`,
    );
    let submitterId = gsRes.rows[0]?.primary_admin_person_id;
    if (!submitterId) {
      const anyPerson = await client.query<{ id: string }>(`SELECT id FROM persons LIMIT 1`);
      submitterId = anyPerson.rows[0]!.id;
    }

    // Replace dummy achievements with real SUST SWE Society achievements
    await client.query(`DELETE FROM achievements`);

    for (const a of REAL_ACHIEVEMENTS) {
      await client.query(
        `INSERT INTO achievements (
           title, people, category, achieved_date, description, image_url,
           status, featured, submitted_by_person_id, moderated_by_person_id
         ) VALUES ($1, $2, $3, $4::date, $5, $6, 'live', $7, $8, $8)`,
        [
          a.title,
          a.people,
          a.category,
          a.achievedDate,
          a.description,
          a.imageUrl,
          Boolean(a.featured),
          submitterId,
        ],
      );
    }

    await client.query('COMMIT');
    console.log(
      `[seed:achievements] Seeded ${REAL_ACHIEVEMENTS.length} real SUST SWE achievements (with official photos).`,
    );
  } catch (err) {
    await client.query('ROLLBACK');
    throw err;
  } finally {
    client.release();
    await pool.end();
  }
}

seedRealAchievements().catch((err: unknown) => {
  console.error('[seed:achievements] Failed:', err instanceof Error ? err.message : err);
  process.exitCode = 1;
});
