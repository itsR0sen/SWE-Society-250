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

const DEMO_PASSWORD = process.env.DEMO_PASSWORD ?? 'DemoPass1234';

interface DemoPersonSeed {
  key: string;
  fullName: string;
  kind: 'student' | 'faculty' | 'alumni';
  email: string;
  regNo: string | null;
  session: string | null;
  deptCode: string;
  designation: string;
  company: string;
  jobRole: string;
  location: string;
  domain: string;
  openToMentor: boolean;
  bio: string;
  skills: string[];
  links: Record<string, string>;
  roles: Array<'admin' | 'moderator' | 'advisor'>;
  paidMember?: boolean;
  committeeSlug?: string;
}

const DEMO_PEOPLE: readonly DemoPersonSeed[] = [
  {
    key: 'advisor',
    fullName: 'Dr. Mahmudul Hasan',
    kind: 'faculty',
    email: 'mhasan-swe@sust.edu',
    regNo: null,
    session: null,
    deptCode: '831',
    designation: 'Professor & Faculty Advisor, Dept. of SWE',
    company: 'Shahjalal University of Science & Technology',
    jobRole: 'Professor',
    location: 'Sylhet, Bangladesh',
    domain: 'Academia',
    openToMentor: true,
    bio: 'Faculty Advisor of SUST SWE Society. Research interests include software engineering, distributed systems, and empirical SE.',
    skills: ['Software Architecture', 'Distributed Systems', 'Research', 'Mentoring'],
    links: { github: 'https://github.com/sust-swe', linkedin: 'https://linkedin.com/in/mhasan-sust' },
    roles: ['advisor'],
    committeeSlug: 'president',
  },
  {
    key: 'faculty2',
    fullName: 'Md. Sadek Ferdous',
    kind: 'faculty',
    email: 'sferdous-swe@sust.edu',
    regNo: null,
    session: null,
    deptCode: '831',
    designation: 'Associate Professor, Dept. of SWE',
    company: 'Shahjalal University of Science & Technology',
    jobRole: 'Associate Professor',
    location: 'Sylhet, Bangladesh',
    domain: 'Research',
    openToMentor: true,
    bio: 'Teaching Cybersecurity, Cloud Computing, and Formal Methods at SUST SWE.',
    skills: ['Cybersecurity', 'Blockchain', 'Cloud', 'Identity Systems'],
    links: { linkedin: 'https://linkedin.com/in/sferdous-sust' },
    roles: [],
    committeeSlug: 'treasurer',
  },
  {
    key: 'gs',
    fullName: 'Shahin Ahmed',
    kind: 'student',
    email: '2021831042@student.sust.edu',
    regNo: '2021831042',
    session: '2021-22',
    deptCode: '831',
    designation: '',
    company: '',
    jobRole: '',
    location: 'Sylhet, Bangladesh',
    domain: 'Software',
    openToMentor: false,
    bio: 'General Secretary, SUST SWE Society (2025-26). Building backend systems in Node.js, Go, and PostgreSQL.',
    skills: ['Node.js', 'PostgreSQL', 'TypeScript', 'Docker'],
    links: { github: 'https://github.com/shahin-sust' },
    roles: ['admin'],
    paidMember: true,
    committeeSlug: 'gs',
  },
  {
    key: 'president',
    fullName: 'Tanvir Rahman',
    kind: 'student',
    email: '2020831011@student.sust.edu',
    regNo: '2020831011',
    session: '2020-21',
    deptCode: '831',
    designation: '',
    company: '',
    jobRole: '',
    location: 'Sylhet, Bangladesh',
    domain: 'Software',
    openToMentor: true,
    bio: 'President, SUST SWE Society. ICPC regionalist and full-stack developer passionate about community building.',
    skills: ['C++', 'Flutter', 'System Design', 'Leadership'],
    links: { github: 'https://github.com/tanvir-sust', linkedin: 'https://linkedin.com/in/tanvir-sust' },
    roles: ['moderator'],
    paidMember: true,
    committeeSlug: 'vp',
  },
  {
    key: 'treasurer',
    fullName: 'Nadia Islam',
    kind: 'student',
    email: '2022831019@student.sust.edu',
    regNo: '2022831019',
    session: '2022-23',
    deptCode: '831',
    designation: '',
    company: '',
    jobRole: '',
    location: 'Sylhet, Bangladesh',
    domain: 'Product',
    openToMentor: false,
    bio: 'Executive Member at SUST SWE Society. Interested in UI/UX engineering, Flutter, and product management.',
    skills: ['Flutter', 'Figma', 'Dart', 'Product Design'],
    links: { github: 'https://github.com/nadia-swe' },
    roles: [],
    paidMember: true,
    committeeSlug: 'exec_member',
  },
  {
    key: 'pubsec',
    fullName: 'Rafiqul Islam',
    kind: 'student',
    email: '2021831008@student.sust.edu',
    regNo: '2021831008',
    session: '2021-22',
    deptCode: '831',
    designation: '',
    company: '',
    jobRole: '',
    location: 'Sylhet, Bangladesh',
    domain: 'ML/AI',
    openToMentor: false,
    bio: 'Tech & Publication Secretary. Organizing coding contests, workshops, and SWE Tech Fest.',
    skills: ['Python', 'PyTorch', 'FastAPI', 'Competitive Programming'],
    links: { github: 'https://github.com/rafiq-swe' },
    roles: ['moderator'],
    paidMember: true,
    committeeSlug: 'publication_sec',
  },
  {
    key: 'orgsec',
    fullName: 'Tasnim Tabassum',
    kind: 'student',
    email: '2022831033@student.sust.edu',
    regNo: '2022831033',
    session: '2022-23',
    deptCode: '831',
    designation: '',
    company: '',
    jobRole: '',
    location: 'Sylhet, Bangladesh',
    domain: 'Software',
    openToMentor: false,
    bio: 'Organizing Secretary, SUST SWE Society. Coordinating alumni talks, orientations, and hackathons.',
    skills: ['React', 'TypeScript', 'Node.js', 'Event Ops'],
    links: { linkedin: 'https://linkedin.com/in/tasnim-swe' },
    roles: [],
    paidMember: true,
    committeeSlug: 'organizing_sec',
  },
  {
    key: 'student1',
    fullName: 'Arafat Hossain',
    kind: 'student',
    email: '2023831012@student.sust.edu',
    regNo: '2023831012',
    session: '2023-24',
    deptCode: '831',
    designation: '',
    company: '',
    jobRole: '',
    location: 'Sylhet, Bangladesh',
    domain: 'Software',
    openToMentor: false,
    bio: '2nd year SWE student exploring backend development and competitive programming.',
    skills: ['C++', 'Java', 'PostgreSQL'],
    links: { github: 'https://github.com/arafat-swe' },
    roles: [],
    paidMember: true,
  },
  {
    key: 'student2',
    fullName: 'Maliha Rahman',
    kind: 'student',
    email: '2022831045@student.sust.edu',
    regNo: '2022831045',
    session: '2022-23',
    deptCode: '831',
    designation: '',
    company: '',
    jobRole: '',
    location: 'Sylhet, Bangladesh',
    domain: 'ML/AI',
    openToMentor: false,
    bio: '3rd year SWE student interested in computer vision, Flutter, and open-source.',
    skills: ['Python', 'Flutter', 'TensorFlow'],
    links: { github: 'https://github.com/maliha-swe' },
    roles: [],
    paidMember: true,
  },
  {
    key: 'student3',
    fullName: 'Sabbir Ahmed',
    kind: 'student',
    email: '2024831007@student.sust.edu',
    regNo: '2024831007',
    session: '2024-25',
    deptCode: '831',
    designation: '',
    company: '',
    jobRole: '',
    location: 'Sylhet, Bangladesh',
    domain: 'Software',
    openToMentor: false,
    bio: '1st year SWE student learning C, data structures, and web basics.',
    skills: ['C', 'HTML', 'CSS'],
    links: {},
    roles: [],
    paidMember: false,
  },
  {
    key: 'student4',
    fullName: 'Tanjina Akter',
    kind: 'student',
    email: '2023831029@student.sust.edu',
    regNo: '2023831029',
    session: '2023-24',
    deptCode: '831',
    designation: '',
    company: '',
    jobRole: '',
    location: 'Sylhet, Bangladesh',
    domain: 'Product',
    openToMentor: false,
    bio: '2nd year SWE student passionate about UI design and mobile app development.',
    skills: ['Figma', 'Dart', 'JavaScript'],
    links: {},
    roles: [],
    paidMember: false,
  },
  {
    key: 'alumni1',
    fullName: 'Farhana Yasmin',
    kind: 'alumni',
    email: '2016831004@student.sust.edu',
    regNo: '2016831004',
    session: '2016-17',
    deptCode: '831',
    designation: '',
    company: 'Google',
    jobRole: 'Senior Software Engineer',
    location: 'London, UK',
    domain: 'Software',
    openToMentor: true,
    bio: 'SUST SWE 2016-17 alum. Working on Cloud Infrastructure at Google London. Happy to help juniors with CV reviews and interview prep!',
    skills: ['Go', 'Kubernetes', 'Distributed Systems', 'System Design'],
    links: { linkedin: 'https://linkedin.com/in/farhana-yasmin-swe', github: 'https://github.com/farhana-swe' },
    roles: [],
  },
  {
    key: 'alumni2',
    fullName: 'Sajid Hossain',
    kind: 'alumni',
    email: '2017831015@student.sust.edu',
    regNo: '2017831015',
    session: '2017-18',
    deptCode: '831',
    designation: '',
    company: 'Brain Station 23',
    jobRole: 'Staff Backend Engineer',
    location: 'Dhaka, Bangladesh',
    domain: 'Software',
    openToMentor: true,
    bio: 'SUST SWE 2017-18. Architecting fintech and high-throughput backend services in Dhaka. Open to mentoring on backend engineering and internships.',
    skills: ['Java', 'Spring Boot', 'PostgreSQL', 'Kafka'],
    links: { linkedin: 'https://linkedin.com/in/sajid-hossain-swe' },
    roles: [],
  },
  {
    key: 'alumni3',
    fullName: 'Mehedi Hasan',
    kind: 'alumni',
    email: '2018831022@student.sust.edu',
    regNo: '2018831022',
    session: '2018-19',
    deptCode: '831',
    designation: '',
    company: 'Meta',
    jobRole: 'ML Research Engineer',
    location: 'Zurich, Switzerland',
    domain: 'ML/AI',
    openToMentor: true,
    bio: 'SUST SWE 2018-19. Applied ML & LLM inference at Meta Zurich. Reach out for graduate school and AI research guidance.',
    skills: ['PyTorch', 'C++', 'LLMs', 'Research'],
    links: { linkedin: 'https://linkedin.com/in/mehedi-hasan-swe', github: 'https://github.com/mehedi-ml' },
    roles: [],
  },
];

async function ensurePaidMembership(
  client: pg.PoolClient,
  personId: string,
  grantedByPersonId: string,
): Promise<void> {
  const existing = await client.query<{ id: string }>(
    `SELECT id FROM memberships WHERE person_id = $1`,
    [personId],
  );
  if (existing.rows.length > 0) return;

  const seq = await client.query<{ nextval: string }>(`SELECT nextval('member_code_seq')`);
  const num = Number(seq.rows[0]!.nextval).toString().padStart(4, '0');
  const memberCode = `SWE-2026-${num}`;

  const mem = await client.query<{ id: string }>(
    `INSERT INTO memberships (person_id, member_code, status, paid_until, granted_by_person_id)
     VALUES ($1, $2, 'active', '2027-06-30', $3)
     RETURNING id`,
    [personId, memberCode, grantedByPersonId],
  );

  await client.query(
    `INSERT INTO membership_payments (membership_id, person_id, amount_bdt, payment_method, reference, recorded_by_person_id)
     VALUES ($1, $2, 1000, 'bkash', $3, $4)`,
    [mem.rows[0]!.id, personId, `SEED-${num}`, grantedByPersonId],
  );
}

async function seedDemoData(): Promise<void> {
  const conn = process.env.MIGRATION_DATABASE_URL ?? process.env.DATABASE_URL;
  if (!conn) {
    throw new Error('DATABASE_URL must be set to run demo seed.');
  }

  const passwordHash = await argon2.hash(DEMO_PASSWORD, {
    type: argon2.argon2id,
    memoryCost: 19456,
    timeCost: 2,
    parallelism: 1,
  });

  const pool = new pg.Pool({ connectionString: conn });
  const client = await pool.connect();

  try {
    await client.query('BEGIN');
    await seedWithClient(client);

    const personIds = new Map<string, string>();

    // 1. Seed persons, users, and person_roles
    for (const p of DEMO_PEOPLE) {
      let personId: string;
      const existingPerson = await client.query<{ id: string }>(
        `SELECT id FROM persons WHERE email = $1`,
        [p.email],
      );

      if (existingPerson.rows.length > 0) {
        personId = existingPerson.rows[0]!.id;
      } else {
        const inserted = await client.query<{ id: string }>(
          `INSERT INTO persons (
             full_name, kind, email, reg_no, session, dept_code,
             designation, company, job_role, location, domain,
             open_to_mentor, bio, skills, links
           ) VALUES (
             $1, $2, $3, $4, $5, $6,
             $7, $8, $9, $10, $11,
             $12, $13, $14, $15::jsonb
           )
           RETURNING id`,
          [
            p.fullName,
            p.kind,
            p.email,
            p.regNo,
            p.session,
            p.deptCode,
            p.designation,
            p.company,
            p.jobRole,
            p.location,
            p.domain,
            p.openToMentor,
            p.bio,
            p.skills,
            JSON.stringify(p.links),
          ],
        );
        personId = inserted.rows[0]!.id;
      }

      personIds.set(p.key, personId);

      // Upsert user account
      await client.query(
        `INSERT INTO users (
           person_id, email, password_hash, email_verified, status, onboarding_complete, approved_at
         ) VALUES ($1, $2, $3, TRUE, 'active', TRUE, NOW())
         ON CONFLICT (email) DO NOTHING`,
        [personId, p.email, passwordHash],
      );

      for (const role of p.roles) {
        await client.query(
          `INSERT INTO person_roles (person_id, role)
           VALUES ($1, $2)
           ON CONFLICT (person_id, role) DO NOTHING`,
          [personId, role],
        );
      }
    }

    const gsId = personIds.get('gs')!;
    const presidentId = personIds.get('president')!;
    const advisorId = personIds.get('advisor')!;
    const pubsecId = personIds.get('pubsec')!;
    const treasurerId = personIds.get('treasurer')!;
    const alumni1Id = personIds.get('alumni1')!;
    const alumni2Id = personIds.get('alumni2')!;

    // 2. Seed active committee term and committee_members
    let termId: string;
    const existingTerm = await client.query<{ id: string }>(
      `SELECT id FROM committee_terms WHERE status = 'active' LIMIT 1`,
    );

    if (existingTerm.rows.length > 0) {
      termId = existingTerm.rows[0]!.id;
    } else {
      const insertedTerm = await client.query<{ id: string }>(
        `INSERT INTO committee_terms (
           name, session, status, starts_at, ends_at, activated_at, created_by_person_id
         ) VALUES (
           'Executive Committee 2025-26', '2025-26', 'active', '2025-07-01', '2026-06-30', NOW(), $1
         )
         RETURNING id`,
        [gsId],
      );
      termId = insertedTerm.rows[0]!.id;
    }

    const posRows = await client.query<{
      id: string;
      slug: string;
      sort_order: number;
      default_responsibilities: string[];
    }>(`SELECT id, slug, sort_order, default_responsibilities FROM committee_positions`);
    const posBySlug = new Map(posRows.rows.map((r) => [r.slug, r]));

    for (const p of DEMO_PEOPLE) {
      if (!p.committeeSlug) continue;
      const pos = posBySlug.get(p.committeeSlug);
      const pid = personIds.get(p.key);
      if (!pos || !pid) continue;

      const alreadyInTerm = await client.query<{ id: string }>(
        `SELECT id FROM committee_members WHERE term_id = $1 AND person_id = $2`,
        [termId, pid],
      );
      if (alreadyInTerm.rows.length > 0) continue;

      await client.query(
        `INSERT INTO committee_members (term_id, person_id, position_id, responsibilities, sort_order)
         VALUES ($1, $2, $3, $4, $5)
         ON CONFLICT (term_id, person_id) DO NOTHING`,
        [termId, pid, pos.id, pos.default_responsibilities, pos.sort_order],
      );
    }

    await client.query(
      `UPDATE society_state
       SET primary_admin_person_id = COALESCE(primary_admin_person_id, $1),
           active_committee_term_id = COALESCE(active_committee_term_id, $2),
           updated_at = NOW()
       WHERE id = 1`,
      [gsId, termId],
    );

    // 3. Seed paid memberships for demo students + any existing student user (e.g. Nafis)
    for (const p of DEMO_PEOPLE) {
      if (p.paidMember) {
        await ensurePaidMembership(client, personIds.get(p.key)!, treasurerId);
      }
    }
    const nafisRes = await client.query<{ id: string }>(
      `SELECT id FROM persons WHERE email = '2023831005@student.sust.edu'`,
    );
    if (nafisRes.rows.length > 0) {
      await ensurePaidMembership(client, nafisRes.rows[0]!.id, treasurerId);
    }

    // 4. Seed posts, comments, and reactions (only if posts table is currently empty)
    const postCount = await client.query<{ cnt: string }>(`SELECT COUNT(*) AS cnt FROM posts`);
    if (Number(postCount.rows[0]!.cnt) === 0) {
      const p1 = await client.query<{ id: string }>(
        `INSERT INTO posts (author_person_id, as_society, text, link_url, status, pinned, moderated_by_person_id, created_at)
         VALUES ($1, TRUE, $2, $3, 'live', TRUE, $1, NOW() - INTERVAL '3 days')
         RETURNING id`,
        [
          gsId,
          'Welcome to the official SUST SWE Society App! Stay updated with department notices, upcoming events, academic calendar deadlines, and connect directly with our alumni mentors around the world.',
          'https://www.sust.edu/d/swe',
        ],
      );

      const p2 = await client.query<{ id: string }>(
        `INSERT INTO posts (author_person_id, as_society, text, link_url, status, pinned, moderated_by_person_id, created_at)
         VALUES ($1, FALSE, $2, $3, 'live', FALSE, $4, NOW() - INTERVAL '2 days')
         RETURNING id`,
        [
          alumni1Id,
          'Hi SUST SWE juniors! I am hosting a 1-hour AMA & Resume Review session next Friday for 3rd and 4th year students preparing for international software engineering internships and new-grad roles. Drop your questions in the comments!',
          null,
          gsId,
        ],
      );

      const p3 = await client.query<{ id: string }>(
        `INSERT INTO posts (author_person_id, as_society, text, link_url, status, pinned, moderated_by_person_id, created_at)
         VALUES ($1, FALSE, $2, $3, 'live', FALSE, $4, NOW() - INTERVAL '1 day')
         RETURNING id`,
        [
          pubsecId,
          'Registration for SUST SWE Tech Fest & Hackathon 2026 is now open! Teams of 3 from any batch can participate in the 24-hour Software Engineering Hackathon and Competitive Programming Contest.',
          'https://swe-society.sust.edu/techfest-2026',
          gsId,
        ],
      );

      await client.query(
        `INSERT INTO posts (author_person_id, as_society, text, status, pinned, moderated_by_person_id, created_at)
         VALUES ($1, FALSE, $2, 'live', FALSE, $3, NOW() - INTERVAL '6 hours')`,
        [
          alumni2Id,
          'Brain Station 23 is opening Summer Software Engineering Internships (Backend & Mobile) for SUST SWE 2021-22 and 2022-23 batches. Feel free to connect with me via the People directory for a referral!',
          gsId,
        ],
      );

      // 1 pending post for moderation queue testing
      await client.query(
        `INSERT INTO posts (author_person_id, as_society, text, status, pinned, created_at)
         VALUES ($1, FALSE, $2, 'pending', FALSE, NOW() - INTERVAL '2 hours')`,
        [
          treasurerId,
          'Reminder: Students who paid the annual society membership fee in cash at the IICT gallery can collect their verified Member ID card from the app profile tab.',
        ],
      );

      // Comments on p2 & p3
      const c1 = await client.query<{ id: string }>(
        `INSERT INTO comments (post_id, author_person_id, text, created_at)
         VALUES ($1, $2, $3, NOW() - INTERVAL '40 hours')
         RETURNING id`,
        [
          p2.rows[0]!.id,
          presidentId,
          'Thank you so much Farhana apu! We will share the Zoom link in the Events tab as well.',
        ],
      );

      await client.query(
        `INSERT INTO comments (post_id, author_person_id, parent_id, text, created_at)
         VALUES ($1, $2, $3, $4, NOW() - INTERVAL '38 hours')`,
        [
          p2.rows[0]!.id,
          alumni1Id,
          c1.rows[0]!.id,
          'Sounds great Tanvir! Looking forward to seeing everyone there.',
        ],
      );

      await client.query(
        `INSERT INTO comments (post_id, author_person_id, text, created_at)
         VALUES ($1, $2, $3, NOW() - INTERVAL '18 hours')`,
        [
          p3.rows[0]!.id,
          treasurerId,
          'Can mixed-batch teams register for the hackathon track?',
        ],
      );

      // Reactions
      const reactionSeeds: Array<[string, string, 'like' | 'celebrate' | 'insightful']> = [
        [p1.rows[0]!.id, presidentId, 'celebrate'],
        [p1.rows[0]!.id, advisorId, 'like'],
        [p1.rows[0]!.id, alumni1Id, 'celebrate'],
        [p2.rows[0]!.id, gsId, 'insightful'],
        [p2.rows[0]!.id, treasurerId, 'like'],
        [p3.rows[0]!.id, alumni2Id, 'celebrate'],
      ];
      for (const [postId, personId, type] of reactionSeeds) {
        await client.query(
          `INSERT INTO post_reactions (post_id, person_id, type)
           VALUES ($1, $2, $3)
           ON CONFLICT (post_id, person_id) DO NOTHING`,
          [postId, personId, type],
        );
      }
    }

    // 5. Seed events (only if empty)
    const eventCount = await client.query<{ cnt: string }>(`SELECT COUNT(*) AS cnt FROM events`);
    if (Number(eventCount.rows[0]!.cnt) === 0) {
      await client.query(
        `INSERT INTO events (title, start_at, ends_at, venue, organizer, description, register_url, created_by_person_id)
         VALUES
           (
             'SUST SWE Tech Fest & Hackathon 2026',
             NOW() + INTERVAL '14 days',
             NOW() + INTERVAL '15 days',
             'IICT Building, Gallery 2 & Lab 3',
             'SUST SWE Society',
             'Flagship 24-hour software engineering hackathon, project showcase, and alumni industry panel featuring engineers from Google, Meta, and leading Bangladeshi tech companies.',
             'https://swe-society.sust.edu/techfest-2026',
             $1
           ),
           (
             'Alumni Career & System Design AMA',
             NOW() + INTERVAL '5 days',
             NOW() + INTERVAL '5 days' + INTERVAL '2 hours',
             'IICT Seminar Room 104 & Online (Zoom)',
             'SUST SWE Alumni Network',
             'Live Q&A with Farhana Yasmin (Google London) and Sajid Hossain (Brain Station 23) covering system design interviews, CV reviews, and internship preparation.',
             'https://swe-society.sust.edu/alumni-ama',
             $2
           ),
           (
             'Freshers'' Reception & Orientation — Batch 2024-25',
             NOW() - INTERVAL '20 days',
             NOW() - INTERVAL '20 days' + INTERVAL '4 hours',
             'SUST Central Auditorium',
             'SUST SWE Society',
             'Welcoming the newest batch of Software Engineering students with faculty speeches, society introduction, and cultural performances.',
             NULL,
             $1
           )`,
        [gsId, advisorId],
      );
    }

    // 6. Seed academic calendar entries (only if empty)
    const calCount = await client.query<{ cnt: string }>(
      `SELECT COUNT(*) AS cnt FROM calendar_entries`,
    );
    if (Number(calCount.rows[0]!.cnt) === 0) {
      await client.query(
        `INSERT INTO calendar_entries (entry_date, title, category, source_url, created_by_person_id)
         VALUES
           (CURRENT_DATE + 7,  'SWE-250 Project Proposal & Prototype Demo', 'deadline', 'https://www.sust.edu/d/swe', $1),
           (CURRENT_DATE + 14, 'SUST SWE Tech Fest & Hackathon Opening',   'society',  'https://swe-society.sust.edu', $2),
           (CURRENT_DATE + 25, 'Semester Final Examination Begins',        'exam',     'https://www.sust.edu/academics', $1),
           (CURRENT_DATE + 40, 'Semester Break & University Holiday',      'holiday',  'https://www.sust.edu/academics', $1)`,
        [advisorId, gsId],
      );
    }

    // 7. Seed achievements (Wall of Fame — only if empty)
    const achCount = await client.query<{ cnt: string }>(`SELECT COUNT(*) AS cnt FROM achievements`);
    if (Number(achCount.rows[0]!.cnt) === 0) {
      await client.query(
        `INSERT INTO achievements (
           title, people, category, achieved_date, description, status, featured,
           submitted_by_person_id, moderated_by_person_id
         ) VALUES
           (
             'ICPC Dhaka Regional 2025 — Top 10 Finish',
             'Tanvir Rahman, Rafiqul Islam, Shahin Ahmed (Team SUST_SWE_Coders)',
             'contest',
             CURRENT_DATE - 35,
             'Placed 7th among 240+ university teams nationwide at the ICPC Asia Dhaka Regional Contest, solving 8 problems.',
             'live',
             TRUE,
             $1,
             $2
           ),
           (
             'Best Student Paper Award — IEEE ICCIT 2025',
             'Dr. Mahmudul Hasan & SWE Distributed Systems Lab',
             'research',
             CURRENT_DATE - 50,
             'Recognized for research on fault-tolerant microservice observability and automated anomaly detection.',
             'live',
             FALSE,
             $3,
             $2
           ),
           (
             'HackNSU 2026 National Hackathon Champions',
             'Nadia Islam, Tasnim Tabassum, Nafis Uddin',
             'hackathon',
             CURRENT_DATE - 12,
             'Won 1st Place out of 90 teams with an offline-first disaster response coordination platform built in Flutter and PostgreSQL.',
             'live',
             FALSE,
             $4,
             $2
           )`,
        [presidentId, gsId, advisorId, treasurerId],
      );
    }

    await client.query('COMMIT');
    console.log('[seed:demo] Demo dataset seeded successfully into PostgreSQL.');
  } catch (err) {
    await client.query('ROLLBACK');
    throw err;
  } finally {
    client.release();
    await pool.end();
  }
}

seedDemoData().catch((err: unknown) => {
  console.error('[seed:demo] Failed:', err instanceof Error ? err.message : err);
  process.exitCode = 1;
});
