import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import dotenv from 'dotenv';
import pg from 'pg';
import argon2 from 'argon2';
import { seedWithClient } from './index.js';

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

interface RawCommitteeEntry {
  term: string;
  role: string;
  name: string;
  email?: string;
  photo?: string;
  note?: string;
}

// Scraped directly from http://3.80.77.251/api/committee (deduplicated & normalized)
const REAL_COMMITTEE_ENTRIES: readonly RawCommitteeEntry[] = [
  // ==================== 7th Executive Committee (Active) ====================
  { term: '7th Executive Committee', role: 'President', name: 'Dr. Mohammad Reza Selim', email: 'selim@sust.edu', photo: 'https://alpha.sust.edu/storage/users/photos/sust-520-64cf90d1.png', note: 'Professor, Dept. of CSE / IICT, SUST' },
  { term: '7th Executive Committee', role: 'Treasurer', name: 'Fazle Rabbi Rakib', email: 'rakib-iict@sust.edu', photo: 'https://alpha.sust.edu/storage/users/photos/sust-790-436465b5.png', note: 'Lecturer, IICT, SUST' },
  { term: '7th Executive Committee', role: 'Vice President', name: 'Mohaiminul Islam Nirob', email: '2021831049@student.sust.edu', photo: 'https://res.cloudinary.com/dtbqfzzdo/image/upload/w_1024,h_1024,q_auto,f_auto/v1776328798/Nirob-21.jpg' },
  { term: '7th Executive Committee', role: 'General Secretary', name: 'Kawsar Ahmmed Hridoy', email: '2021831025@student.sust.edu', photo: 'https://res.cloudinary.com/dtbqfzzdo/image/upload/w_1024,h_1024,q_auto,f_auto/v1767552041/2021831017.jpg' },
  { term: '7th Executive Committee', role: 'Assistant General Secretary', name: 'Hasin Ishrak', email: '2022831046@student.sust.edu', photo: 'https://avatars.githubusercontent.com/u/168259982?v=4' },
  { term: '7th Executive Committee', role: 'Organizing Secretary', name: 'Ashraful Alam', email: '2022831006@student.sust.edu', photo: 'https://i.postimg.cc/V6d5cvsT/Ashraful-22.jpg' },
  { term: '7th Executive Committee', role: 'Publication Secretary', name: 'Md. Saiduzzaman Sajeeb', email: '2022831008@student.sust.edu', photo: 'https://i.postimg.cc/tC5b2ypV/S_Sajeeb_22.jpg' },
  { term: '7th Executive Committee', role: 'Sports Secretary', name: 'Tareq Monowar', email: '2022831024@student.sust.edu', photo: 'https://avatars.githubusercontent.com/u/168743415?v=4' },
  { term: '7th Executive Committee', role: 'Assistant Organizing Secretary', name: 'Md. Mosharof Hossain', email: '2023831042@student.sust.edu', photo: 'https://res.cloudinary.com/dtbqfzzdo/image/upload/w_1024,h_1024,q_auto,f_auto/v1748352925/vpumi0lzd2goedvlmkjf.png' },
  { term: '7th Executive Committee', role: 'Assistant Publication Secretary', name: 'Joydip Majumdar Borno', email: '2023831004@student.sust.edu', photo: 'https://res.cloudinary.com/dtbqfzzdo/image/upload/w_1024,h_1024,q_auto,f_auto/v1772941316/Borno-23.jpg' },
  { term: '7th Executive Committee', role: 'Assistant Sports Secretary', name: 'Md. Fardin Islam', email: '2023831013@student.sust.edu', photo: 'https://res.cloudinary.com/dtbqfzzdo/image/upload/w_1024,h_1024,q_auto,f_auto/v1742270670/vjzx6uezkogrhugda5bk.jpg' },
  { term: '7th Executive Committee', role: 'Executive Member', name: 'Snaha Das Bonosree', email: '2021831008@student.sust.edu', note: '2021-22' },
  { term: '7th Executive Committee', role: 'Executive Member', name: 'Md. Sabuj Mahud', email: '2021831044@student.sust.edu', photo: 'https://res.cloudinary.com/dtbqfzzdo/image/upload/w_1024,h_1024,q_auto,f_auto/v1788920803/2021831044.jpg', note: '2021-22' },
  { term: '7th Executive Committee', role: 'Executive Member', name: 'Promit Pallab Sarkar', email: '2022831011@student.sust.edu', photo: 'https://res.cloudinary.com/dtbqfzzdo/image/upload/w_1024,h_1024,q_auto,f_auto/v1788445930/2022831011_px8t.jpg', note: '2022-23' },
  { term: '7th Executive Committee', role: 'Executive Member', name: 'Ankit Chowdhury', email: '2023831037@student.sust.edu', photo: 'https://res.cloudinary.com/dtbqfzzdo/image/upload/w_1024,h_1024,q_auto,f_auto/v1760179054/o2gxkyjv0tefgumpdufl.jpg', note: '2023-24' },
  { term: '7th Executive Committee', role: 'Executive Member', name: 'Abu Ahosun Anonno', email: '2024831031@student.sust.edu', photo: 'https://res.cloudinary.com/dtbqfzzdo/image/upload/w_1024,h_1024,q_auto,f_auto/v1783853509/2024831035_dyez.jpg', note: '2024-25' },

  // ==================== 6th Executive Committee (Archived) ====================
  { term: '6th Executive Committee', role: 'President', name: 'Mohammad Abdullah Al Mumin', email: 'mumin-iict@sust.edu', note: 'Director, IICT, SUST' },
  { term: '6th Executive Committee', role: 'Treasurer', name: 'Mahfuzur Rahman Emon', email: 'emon-iict@sust.edu', photo: 'https://alpha.sust.edu/storage/faculty/photos/bPv1n8eMgklI6SKssUFbPeaSdAiD4XVyt3Y3blll.jpg', note: 'Lecturer, IICT, SUST' },
  { term: '6th Executive Committee', role: 'Vice President', name: 'Abu Sayeid Sawon', photo: 'https://res.cloudinary.com/djx7nzzzq/image/upload/w_1024,h_1024,q_auto,f_auto/v1751768609/dhhkhib4pxosza9pv3zn.webp' },
  { term: '6th Executive Committee', role: 'General Secretary', name: 'Mustakin Ebne Mazid (Shovon)', photo: 'https://res.cloudinary.com/djx7nzzzq/image/upload/w_1024,h_1024,q_auto,f_auto/v1751768346/qn7n8sphfoj6oohmyzla.webp' },
  { term: '6th Executive Committee', role: 'Assistant General Secretary', name: 'Kawsar Ahmmed Hridoy', photo: 'https://res.cloudinary.com/dtbqfzzdo/image/upload/w_1024,h_1024,q_auto,f_auto/v1767552041/2021831017.jpg' },
  { term: '6th Executive Committee', role: 'Organizing Secretary', name: 'Mohaiminul Islam Nirob', photo: 'https://res.cloudinary.com/dtbqfzzdo/image/upload/w_1024,h_1024,q_auto,f_auto/v1776328798/Nirob-21.jpg' },
  { term: '6th Executive Committee', role: 'Assistant Organizing Secretary', name: 'Hasin Ishrak', photo: 'https://avatars.githubusercontent.com/u/168259982?v=4' },
  { term: '6th Executive Committee', role: 'Publication Secretary', name: 'Mahabub Rana Saikat' },
  { term: '6th Executive Committee', role: 'Assistant Publication Secretary', name: 'Mehedi Hasan Maruf', photo: 'https://avatars.githubusercontent.com/u/137112466' },
  { term: '6th Executive Committee', role: 'Sports Secretary', name: 'Tushar Das', photo: 'https://res.cloudinary.com/dtbqfzzdo/image/upload/w_1024,h_1024,q_auto,f_auto/v1766937020/Tushar.png' },
  { term: '6th Executive Committee', role: 'Assistant Sports Secretary', name: 'Tareq Monowar', photo: 'https://avatars.githubusercontent.com/u/168743415?v=4' },
  { term: '6th Executive Committee', role: 'Executive Member', name: 'Mahfuzul Hasan Shifat', photo: 'https://res.cloudinary.com/dtbqfzzdo/image/upload/w_1024,h_1024,q_auto,f_auto/v1760678343/nyotnwezv2x1v1sptrzo.jpg' },
  { term: '6th Executive Committee', role: 'Executive Member', name: 'Arif Rabbani', photo: 'https://res.cloudinary.com/dtbqfzzdo/image/upload/w_1024,h_1024,q_auto,f_auto/v1761532250/ucsdimlzcpe4ngaym1le.jpg' },
  { term: '6th Executive Committee', role: 'Executive Member', name: 'Rahimul Hasan', photo: 'https://res.cloudinary.com/dtbqfzzdo/image/upload/w_1024,h_1024,q_auto,f_auto/v1776329003/Rahimul-21.jpg' },
  { term: '6th Executive Committee', role: 'Executive Member', name: 'Snaha Das Bonosree', note: '2021-22' },
  { term: '6th Executive Committee', role: 'Executive Member', name: 'Tasnuva Tamacchin Nihat', note: '2022-23' },
  { term: '6th Executive Committee', role: 'Executive Member', name: 'Promit Pallab Sarkar', photo: 'https://res.cloudinary.com/dtbqfzzdo/image/upload/w_1024,h_1024,q_auto,f_auto/v1788445930/2022831011_px8t.jpg', note: '2022-23' },
  { term: '6th Executive Committee', role: 'Executive Member', name: 'Shahriar Habib Fagun' },
  { term: '6th Executive Committee', role: 'Executive Member', name: 'Fahim Ahmed Tanvir', photo: 'https://res.cloudinary.com/dtbqfzzdo/image/upload/w_1024,h_1024,q_auto,f_auto/v1741977462/dmoxktpvf9umj8lkiehk.jpg' },

  // ==================== 5th Executive Committee (Archived) ====================
  { term: '5th Executive Committee', role: 'Treasurer', name: 'Mahfuzur Rahman Emon', email: 'emon-iict@sust.edu', photo: 'https://alpha.sust.edu/storage/faculty/photos/bPv1n8eMgklI6SKssUFbPeaSdAiD4XVyt3Y3blll.jpg', note: 'Lecturer, IICT, SUST' },
  { term: '5th Executive Committee', role: 'Vice President', name: 'Ridwanur Rashid Siam', photo: 'https://res.cloudinary.com/dtbqfzzdo/image/upload/w_1024,h_1024,q_auto,f_auto/v1792983703/Siam-19.jpg' },
  { term: '5th Executive Committee', role: 'General Secretary', name: 'Md. Mehrajul Islam' },
  { term: '5th Executive Committee', role: 'Assistant General Secretary', name: 'Mustakin Ebne Mazid (Shovon)', photo: 'https://res.cloudinary.com/djx7nzzzq/image/upload/w_1024,h_1024,q_auto,f_auto/v1751768346/qn7n8sphfoj6oohmyzla.webp' },
  { term: '5th Executive Committee', role: 'Organizing Secretary', name: 'Emran Ahmed Emon', photo: 'https://res.cloudinary.com/dtbqfzzdo/image/upload/w_1024,h_1024,q_auto,f_auto/v1761531944/mmme08x6vqi4ypxjarky.jpg' },
  { term: '5th Executive Committee', role: 'Publication Secretary', name: 'Nixon Deb Antu', photo: 'https://res.cloudinary.com/djx7nzzzq/image/upload/w_1024,h_1024,q_auto,f_auto/v1730102475/kawmeitcbxruor3qcfxd.webp' },
  { term: '5th Executive Committee', role: 'Sports Secretary', name: 'Abu Sayeid Sawon', photo: 'https://res.cloudinary.com/djx7nzzzq/image/upload/w_1024,h_1024,q_auto,f_auto/v1751768609/dhhkhib4pxosza9pv3zn.webp' },
  { term: '5th Executive Committee', role: 'Assistant Publication Secretary', name: 'Gilman Md. Rejuan', photo: 'https://res.cloudinary.com/dtbqfzzdo/image/upload/w_1024,h_1024,q_auto,f_auto/v1761532051/hhoo3upryzglkxvciq7d.jpg' },
  { term: '5th Executive Committee', role: 'Executive Member', name: 'Horipriya Das Arpita', note: '2019-20' },
  { term: '5th Executive Committee', role: 'Executive Member', name: 'Bijon Saha', photo: 'https://res.cloudinary.com/dtbqfzzdo/image/upload/w_1024,h_1024,q_auto,f_auto/v1772370489/Bijon-19.jpg', note: '2019-20' },
  { term: '5th Executive Committee', role: 'Executive Member', name: 'Sadia Farzana Jessi', note: '2020-21' },
  { term: '5th Executive Committee', role: 'Executive Member', name: 'S.M. Yasin Bashar', photo: 'https://res.cloudinary.com/dtbqfzzdo/image/upload/w_1024,h_1024,q_auto,f_auto/v1761617580/j2cjzsfapymtupp3jb4x.jpg', note: '2020-21' },
  { term: '5th Executive Committee', role: 'Executive Member', name: 'Md Minhajul Islam Borson', photo: 'https://res.cloudinary.com/dtbqfzzdo/image/upload/w_1024,h_1024,q_auto,f_auto/v1767151866/Borson-21.jpg', note: '2021-22' },
  { term: '5th Executive Committee', role: 'Executive Member', name: 'Shahriar Hossen Sajib', note: '2021-22' },
  { term: '5th Executive Committee', role: 'Executive Member', name: 'Tasnuva Tamacchin Nihat', note: '2022-23' },
  { term: '5th Executive Committee', role: 'Executive Member', name: 'Nasim Khan Milon', photo: 'https://i.postimg.cc/MHJwrpn1/Nasim-22.png', note: '2022-23' },

  // ==================== 4th Executive Committee (Archived) ====================
  { term: '4th Executive Committee', role: 'Vice President', name: 'Prottya Roy Chayan' },
  { term: '4th Executive Committee', role: 'General Secretary', name: 'Mohammed Mazhar Ali Shawon', photo: 'https://res.cloudinary.com/dtbqfzzdo/image/upload/w_1024,h_1024,q_auto,f_auto/v1780396616/2018831050.jpg' },
  { term: '4th Executive Committee', role: 'Assistant General Secretary', name: 'Ariful Islam Shanto', photo: 'https://res.cloudinary.com/dtbqfzzdo/image/upload/w_1024,h_1024,q_auto,f_auto/v1771953105/2019831029.jpg' },
  { term: '4th Executive Committee', role: 'Organizing Secretary', name: 'Md. Mehrajul Islam' },
  { term: '4th Executive Committee', role: 'Publication Secretary', name: 'Samiul Islam Mugdha' },
  { term: '4th Executive Committee', role: 'Sports Secretary', name: 'Rifat Shariar Sakil', photo: 'https://res.cloudinary.com/dtbqfzzdo/image/upload/w_1024,h_1024,q_auto,f_auto/v1758977416/auwhwj9wjqxyecq7qp0e.jpg' },
  { term: '4th Executive Committee', role: 'Assistant Publication Secretary', name: 'Ridwanur Rashid Siam', photo: 'https://res.cloudinary.com/dtbqfzzdo/image/upload/w_1024,h_1024,q_auto,f_auto/v1792983703/Siam-19.jpg' },
  { term: '4th Executive Committee', role: 'Executive Member', name: 'Nishat Tafannum Sejuty', note: '2018-19' },
  { term: '4th Executive Committee', role: 'Executive Member', name: 'Maruf Pulok', note: '2018-19' },
  { term: '4th Executive Committee', role: 'Executive Member', name: 'Jisan Ahmed', photo: 'https://res.cloudinary.com/dtbqfzzdo/image/upload/w_1024,h_1024,q_auto,f_auto/v1769671992/2019831040.jpg', note: '2019-20' },
  { term: '4th Executive Committee', role: 'Executive Member', name: 'Taufiq Ahmed', note: '2019-20' },
  { term: '4th Executive Committee', role: 'Executive Member', name: 'Emran Ahmed Emon', photo: 'https://res.cloudinary.com/dtbqfzzdo/image/upload/w_1024,h_1024,q_auto,f_auto/v1761531944/mmme08x6vqi4ypxjarky.jpg', note: '2020-21' },
  { term: '4th Executive Committee', role: 'Executive Member', name: 'Amit Kumar Sharma', photo: 'https://res.cloudinary.com/dtbqfzzdo/image/upload/w_1024,h_1024,q_auto,f_auto/v1759030945/boyme10d96krl7ayhbql.jpg', note: '2020-21' },
  { term: '4th Executive Committee', role: 'Executive Member', name: 'Hazera Akter Ritu', note: '2021-22' },
  { term: '4th Executive Committee', role: 'Executive Member', name: 'Uthfol Ghosh', photo: 'https://res.cloudinary.com/dtbqfzzdo/image/upload/w_1024,h_1024,q_auto,f_auto/v1766937193/Uthfol-21.jpg', note: '2021-22' },

  // ==================== 3rd Executive Committee (Archived) ====================
  { term: '3rd Executive Committee', role: 'Vice President', name: 'Souhardya Saha', photo: 'https://res.cloudinary.com/dtbqfzzdo/image/upload/w_1024,h_1024,q_auto,f_auto/v1769401530/2017831024.jpg' },
  { term: '3rd Executive Committee', role: 'General Secretary', name: 'Mahfuzur Rahman Emon', email: 'emon-iict@sust.edu', photo: 'https://alpha.sust.edu/storage/faculty/photos/bPv1n8eMgklI6SKssUFbPeaSdAiD4XVyt3Y3blll.jpg' },
  { term: '3rd Executive Committee', role: 'Assistant General Secretary', name: 'Mohammed Mazhar Ali Shawon', photo: 'https://res.cloudinary.com/dtbqfzzdo/image/upload/w_1024,h_1024,q_auto,f_auto/v1780396616/2018831050.jpg' },
  { term: '3rd Executive Committee', role: 'Publication Secretary', name: 'Fahim Iftekhar Efto', photo: 'https://res.cloudinary.com/dtbqfzzdo/image/upload/w_1024,h_1024,q_auto,f_auto/v1771240595/2018831052.jpg' },
  { term: '3rd Executive Committee', role: 'Assistant Publication Secretary', name: 'Siam Ahmed' },
  { term: '3rd Executive Committee', role: 'Organizing Secretary', name: 'Kawsar Ahmed Bappy' },
  { term: '3rd Executive Committee', role: 'Sports Secretary', name: 'Nafizur Rahman Sizan', photo: 'https://res.cloudinary.com/dtbqfzzdo/image/upload/w_1024,h_1024,q_auto,f_auto/v1760775109/ce9td1wmqbbmrvime0ho.jpg' },
  { term: '3rd Executive Committee', role: 'Executive Member', name: 'Naim Uddin', note: '2017-18' },
  { term: '3rd Executive Committee', role: 'Executive Member', name: 'Suhaib Ahmed', note: '2018-19' },
  { term: '3rd Executive Committee', role: 'Executive Member', name: 'Md. Mehrajul Islam', note: '2019-20' },
];

const ROLE_TO_SLUG: Record<string, string> = {
  'president': 'president',
  'treasurer': 'treasurer',
  'vice president': 'vp',
  'general secretary': 'gs',
  'assistant general secretary': 'joint_gs',
  'organizing secretary': 'organizing_sec',
  'assistant organizing secretary': 'asst_organizing_sec',
  'sports secretary': 'sports_sec',
  'assistant sports secretary': 'asst_sports_sec',
  'publication secretary': 'publication_sec',
  'assistant publication secretary': 'asst_publication_sec',
  'executive member': 'exec_member',
};

const FACULTY_NAMES = new Set([
  'Dr. Mohammad Reza Selim',
  'Fazle Rabbi Rakib',
  'Mohammad Abdullah Al Mumin',
  'Mahfuzur Rahman Emon',
]);

const TERM_DEFS: Array<{ name: string; session: string; status: 'active' | 'archived' }> = [
  { name: '7th Executive Committee', session: '7th EC', status: 'active' },
  { name: '6th Executive Committee', session: '6th EC', status: 'archived' },
  { name: '5th Executive Committee', session: '5th EC', status: 'archived' },
  { name: '4th Executive Committee', session: '4th EC', status: 'archived' },
  { name: '3rd Executive Committee', session: '3rd EC', status: 'archived' },
];

const SHOWCASE_SKILLS: string[][] = [
  ['Flutter', 'Dart', 'PostgreSQL', 'Node.js'],
  ['C++', 'Algorithms', 'Python', 'System Design'],
  ['TypeScript', 'React', 'Docker', 'AWS'],
  ['Java', 'Spring Boot', 'Microservices', 'SQL'],
  ['Python', 'PyTorch', 'Machine Learning', 'FastAPI'],
  ['Go', 'Kubernetes', 'Linux', 'Distributed Systems'],
  ['UI/UX', 'Figma', 'Flutter', 'Product Design'],
];

const SHOWCASE_COMPANIES: Array<{ company: string; jobRole: string; location: string; domain: string }> = [
  { company: 'Cefalo Bangladesh', jobRole: 'Software Engineer', location: 'Dhaka, Bangladesh', domain: 'Software' },
  { company: 'Enosis Solutions', jobRole: 'Senior Software Engineer', location: 'Dhaka, Bangladesh', domain: 'Software' },
  { company: 'Brain Station 23', jobRole: 'Backend Engineer', location: 'Dhaka, Bangladesh', domain: 'Software' },
  { company: 'Pathao', jobRole: 'Mobile Engineer', location: 'Dhaka, Bangladesh', domain: 'Product' },
  { company: 'Optimizely', jobRole: 'Full-Stack Engineer', location: 'Dhaka, Bangladesh', domain: 'Software' },
  { company: 'BJIT', jobRole: 'ML Engineer', location: 'Dhaka, Bangladesh', domain: 'ML/AI' },
  { company: 'Therap BD', jobRole: 'Software Engineer', location: 'Dhaka, Bangladesh', domain: 'Software' },
];

function parseStudentRegAndSession(email?: string): { regNo: string | null; session: string | null } {
  if (!email) return { regNo: null, session: null };
  const m = /^(\d{4})831(\d{3})@student\.sust\.edu$/.exec(email);
  if (!m) return { regNo: null, session: null };
  const year = Number(m[1]);
  const nextShort = String((year + 1) % 100).padStart(2, '0');
  return { regNo: `${m[1]}831${m[2]}`, session: `${year}-${nextShort}` };
}

function defaultYearForTerm(term: string, note?: string): number {
  if (note && /^(\d{4})-\d{2}$/.test(note)) {
    return Number(note.slice(0, 4));
  }
  if (term.startsWith('7th')) return 2022;
  if (term.startsWith('6th')) return 2020;
  if (term.startsWith('5th')) return 2019;
  if (term.startsWith('4th')) return 2018;
  return 2017;
}

async function seedRealCommittees(): Promise<void> {
  const conn = process.env.MIGRATION_DATABASE_URL ?? process.env.DATABASE_URL;
  if (!conn) {
    throw new Error('DATABASE_URL must be set.');
  }

  const pool = new pg.Pool({ connectionString: conn });
  const client = await pool.connect();

  try {
    await client.query('BEGIN');
    await seedWithClient(client);

    // 1. Remove all dummy committee terms & authority transfer references
    await client.query(`UPDATE society_state SET active_committee_term_id = NULL WHERE id = 1`);
    await client.query(`DELETE FROM authority_transfers`);
    await client.query(`DELETE FROM committee_members`);
    await client.query(`DELETE FROM committee_terms`);

    // Move dummy Rafiqul Islam off 2021831008 if still present
    const rafiqRes = await client.query<{ id: string }>(
      `SELECT id FROM persons WHERE email = '2021831008@student.sust.edu' AND full_name = 'Rafiqul Islam'`,
    );
    if (rafiqRes.rows.length > 0) {
      await client.query(
        `UPDATE persons SET email = '2021831088@student.sust.edu', reg_no = '2021831088', updated_at = NOW() WHERE id = $1`,
        [rafiqRes.rows[0]!.id],
      );
      await client.query(
        `UPDATE users SET email = '2021831088@student.sust.edu', updated_at = NOW() WHERE person_id = $1`,
        [rafiqRes.rows[0]!.id],
      );
    }

    // 2. Load positions map
    const posRes = await client.query<{
      id: string;
      slug: string;
      sort_order: number;
      default_responsibilities: string[];
    }>(`SELECT id, slug, sort_order, default_responsibilities FROM committee_positions`);
    const posBySlug = new Map(posRes.rows.map((r) => [r.slug, r]));

    // 3. Create the 5 real committee terms
    const termIds = new Map<string, string>();
    for (const t of TERM_DEFS) {
      const ins = await client.query<{ id: string }>(
        `INSERT INTO committee_terms (name, session, status, activated_at, archived_at)
         VALUES ($1, $2, $3, $4, $5)
         RETURNING id`,
        [
          t.name,
          t.session,
          t.status,
          t.status === 'active' ? new Date() : null,
          t.status === 'archived' ? new Date() : null,
        ],
      );
      termIds.set(t.name, ins.rows[0]!.id);
    }

    // 4. Upsert real persons with official/fallback SUST emails + showcase profile fields
    const personIdByName = new Map<string, string>();
    let fallbackRollCounter = 501;
    let showcaseIdx = 0;

    for (const entry of REAL_COMMITTEE_ENTRIES) {
      const termId = termIds.get(entry.term)!;
      const slug = ROLE_TO_SLUG[entry.role.toLowerCase()];
      const pos = slug ? posBySlug.get(slug) : undefined;
      if (!pos) {
        throw new Error(`Unknown committee role "${entry.role}"`);
      }

      const isFaculty = FACULTY_NAMES.has(entry.name);
      const photoUrl = entry.photo
        ? (entry.photo.startsWith('http') ? entry.photo : `${SITE_BASE}${entry.photo}`)
        : '';
      const kind: 'faculty' | 'student' | 'alumni' = isFaculty
        ? 'faculty'
        : (entry.term === '7th Executive Committee' ? 'student' : 'alumni');

      let personId = personIdByName.get(entry.name);

      // Determine email, reg_no, session
      let finalEmail = entry.email ? entry.email.toLowerCase() : null;
      let parsed = isFaculty ? { regNo: null, session: null } : parseStudentRegAndSession(finalEmail ?? undefined);

      if (!personId && finalEmail) {
        const byEmail = await client.query<{ id: string }>(
          `SELECT id FROM persons WHERE email = $1`,
          [finalEmail],
        );
        if (byEmail.rows.length > 0) {
          personId = byEmail.rows[0]!.id;
        }
      }

      if (!personId) {
        const byName = await client.query<{ id: string; email: string | null }>(
          `SELECT id, email FROM persons WHERE LOWER(full_name) = LOWER($1) LIMIT 1`,
          [entry.name],
        );
        if (byName.rows.length > 0) {
          personId = byName.rows[0]!.id;
          if (!finalEmail && byName.rows[0]!.email) {
            finalEmail = byName.rows[0]!.email;
            parsed = isFaculty ? { regNo: null, session: null } : parseStudentRegAndSession(finalEmail);
          }
        }
      }

      // If still no email, generate a clean non-colliding SUST email
      if (!finalEmail) {
        if (isFaculty) {
          const base = entry.name.toLowerCase().replace(/[^a-z]+/g, '.').replace(/^\.|\.$/g, '').slice(0, 20);
          finalEmail = `${base}-iict@sust.edu`;
        } else {
          const yr = defaultYearForTerm(entry.term, entry.note);
          let roll = fallbackRollCounter;
          fallbackRollCounter += 1;
          let candidateReg = `${yr}831${String(roll).padStart(3, '0')}`;
          let candidateEmail = `${candidateReg}@student.sust.edu`;
          // Ensure no DB collision
          while (true) {
            const clash = await client.query<{ id: string }>(
              `SELECT id FROM persons WHERE email = $1 OR reg_no = $2`,
              [candidateEmail, candidateReg],
            );
            if (clash.rows.length === 0) break;
            roll = fallbackRollCounter++;
            candidateReg = `${yr}831${String(roll).padStart(3, '0')}`;
            candidateEmail = `${candidateReg}@student.sust.edu`;
          }
          finalEmail = candidateEmail;
          parsed = parseStudentRegAndSession(finalEmail);
        }
      }

      const skills = SHOWCASE_SKILLS[showcaseIdx % SHOWCASE_SKILLS.length]!;
      const career = SHOWCASE_COMPANIES[showcaseIdx % SHOWCASE_COMPANIES.length]!;
      showcaseIdx += 1;

      const designation = isFaculty ? (entry.note || 'Faculty, Dept. of SWE / IICT, SUST') : '';
      const bio = isFaculty
        ? `${entry.role} of ${entry.term}, SUST SWE Society. Guiding students in software engineering and research.`
        : kind === 'student'
          ? `${entry.role}, ${entry.term} — Dept. of Software Engineering, SUST. Active contributor to society events and student community.`
          : `Former ${entry.role} (${entry.term}), SUST SWE Society. Working as ${career.jobRole} at ${career.company}.`;
      const location = kind === 'alumni' ? career.location : 'Sylhet, Bangladesh';
      const domain = isFaculty ? 'Academia' : (kind === 'alumni' ? career.domain : 'Software');
      const company = kind === 'alumni' ? career.company : (isFaculty ? 'Shahjalal University of Science & Technology' : '');
      const jobRole = kind === 'alumni' ? career.jobRole : (isFaculty ? designation : '');
      const openToMentor = kind === 'alumni' || isFaculty;

      if (personId) {
        await client.query(
          `UPDATE persons
           SET full_name = $2,
               email = COALESCE(email, $3),
               reg_no = CASE WHEN kind = 'faculty' THEN NULL ELSE COALESCE(reg_no, $4) END,
               session = CASE WHEN kind = 'faculty' THEN NULL ELSE COALESCE(session, $5) END,
               designation = CASE WHEN $6 <> '' THEN $6 ELSE designation END,
               photo_url = CASE WHEN $7 <> '' THEN $7 ELSE photo_url END,
               bio = CASE WHEN bio = '' THEN $8 ELSE bio END,
               skills = CASE WHEN cardinality(skills) = 0 THEN $9 ELSE skills END,
               location = CASE WHEN location = '' THEN $10 ELSE location END,
               domain = CASE WHEN domain = '' THEN $11 ELSE domain END,
               company = CASE WHEN company = '' THEN $12 ELSE company END,
               job_role = CASE WHEN job_role = '' THEN $13 ELSE job_role END,
               open_to_mentor = CASE WHEN $14 THEN TRUE ELSE open_to_mentor END,
               updated_at = NOW()
           WHERE id = $1`,
          [
            personId,
            entry.name,
            finalEmail,
            parsed.regNo,
            parsed.session,
            designation,
            photoUrl,
            bio,
            skills,
            location,
            domain,
            company,
            jobRole,
            openToMentor,
          ],
        );
      } else {
        const ins = await client.query<{ id: string }>(
          `INSERT INTO persons (
             full_name, kind, email, reg_no, session, designation, photo_url,
             bio, skills, location, domain, company, job_role, open_to_mentor
           ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14)
           RETURNING id`,
          [
            entry.name,
            kind,
            finalEmail,
            parsed.regNo,
            parsed.session,
            designation,
            photoUrl,
            bio,
            skills,
            location,
            domain,
            company,
            jobRole,
            openToMentor,
          ],
        );
        personId = ins.rows[0]!.id;
      }

      personIdByName.set(entry.name, personId);

      // Ensure active login account for all 7th EC members (password = email prefix before @)
      if (entry.term === '7th Executive Committee' && finalEmail) {
        const existingUser = await client.query<{ id: string }>(
          `SELECT id FROM users WHERE person_id = $1 OR email = $2`,
          [personId, finalEmail],
        );
        if (existingUser.rows.length === 0) {
          const prefix = finalEmail.slice(0, finalEmail.indexOf('@'));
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
            [personId, finalEmail, passwordHash],
          );
        }
      }

      await client.query(
        `INSERT INTO committee_members (term_id, person_id, position_id, responsibilities, sort_order)
         VALUES ($1, $2, $3, $4, $5)
         ON CONFLICT (term_id, person_id) DO NOTHING`,
        [termId, personId, pos.id, pos.default_responsibilities, pos.sort_order],
      );
    }

    // 5. Point society_state to 7th Executive Committee & set official 7th EC roles
    const seventhTermId = termIds.get('7th Executive Committee')!;
    const kawsarId = personIdByName.get('Kawsar Ahmmed Hridoy')!;
    await client.query(
      `UPDATE society_state
       SET active_committee_term_id = $1,
           primary_admin_person_id = $2,
           updated_at = NOW()
       WHERE id = 1`,
      [seventhTermId, kawsarId],
    );

    const roleAssignments: Array<[string, 'admin' | 'moderator' | 'advisor']> = [
      ['Kawsar Ahmmed Hridoy', 'admin'],
      ['Hasin Ishrak', 'admin'],
      ['Dr. Mohammad Reza Selim', 'advisor'],
      ['Fazle Rabbi Rakib', 'advisor'],
      ['Mohaiminul Islam Nirob', 'moderator'],
      ['Ashraful Alam', 'moderator'],
      ['Md. Saiduzzaman Sajeeb', 'moderator'],
    ];
    for (const [name, role] of roleAssignments) {
      const pid = personIdByName.get(name);
      if (pid) {
        await client.query(
          `INSERT INTO person_roles (person_id, role) VALUES ($1, $2) ON CONFLICT DO NOTHING`,
          [pid, role],
        );
      }
    }

    await client.query('COMMIT');
    console.log(
      `[seed:committee] Seeded 5 real executive committees with emails & showcase profiles for all ${personIdByName.size} unique members.`,
    );
  } catch (err) {
    await client.query('ROLLBACK');
    throw err;
  } finally {
    client.release();
    await pool.end();
  }
}

seedRealCommittees().catch((err: unknown) => {
  console.error('[seed:committee] Failed:', err instanceof Error ? err.message : err);
  process.exitCode = 1;
});
