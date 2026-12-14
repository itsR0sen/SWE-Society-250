import { pool, query } from './pool.js';
import { hashPassword } from '../services/crypto.js';

async function seed() {
  const defaultHash = await hashPassword('DemoPass123');

  // 1. Seed Users (GS, Faculty Advisor, Committee, Students, Alumni Mentors)
  const users = [
    {
      name: 'Shahin Ahmed',
      email: 'shahin.gs@student.sust.edu',
      regNo: '2021831042',
      session: '2021-22',
      type: 'student',
      approved: true,
      isMember: true,
      memberId: 'SWE-2026-0001',
      role: 'gs',
      bio: 'General Secretary, SUST SWE Society. Building mobile and distributed systems.',
      skills: ['Flutter', 'Dart', 'PostgreSQL', 'Node.js', 'System Design'],
      links: {
        linkedin: 'shahin-ahmed-swe',
        github: 'shahin-swe',
        codeforces: 'shahin_sust',
      },
    },
    {
      name: 'Dr. Mahmudul Hasan',
      email: 'advisor@sust.edu',
      regNo: 'FAC-SWE-01',
      session: 'Faculty',
      type: 'faculty',
      approved: true,
      isMember: true,
      memberId: 'SWE-FAC-0001',
      role: 'advisor',
      jobRole: 'Associate Professor',
      bio: 'Faculty Advisor, SUST SWE Society. Department of Software Engineering, IICT.',
      skills: ['Software Architecture', 'Research', 'Mentoring'],
      links: { linkedin: 'dr-mahmudul-hasan-sust' },
    },
    {
      name: 'Tanvir Rahman',
      email: 'tanvir.president@student.sust.edu',
      regNo: '2020831011',
      session: '2020-21',
      type: 'student',
      approved: true,
      isMember: true,
      memberId: 'SWE-2026-0002',
      role: 'committee',
      bio: 'President, SUST SWE Society 2025-26.',
      skills: ['Go', 'Backend', 'Docker', 'Leadership'],
      links: { linkedin: 'tanvir-rahman-swe', github: 'tanvir-sust' },
    },
    {
      name: 'Nadia Islam',
      email: 'nadia@student.sust.edu',
      regNo: '2022831019',
      session: '2022-23',
      type: 'student',
      approved: true,
      isMember: true,
      memberId: 'SWE-2026-0003',
      role: 'user',
      bio: 'Competitive programmer and Flutter UI/UX enthusiast.',
      skills: ['C++', 'Algorithms', 'Figma', 'Flutter'],
      links: { github: 'nadia-islam', codeforces: 'nadia_cf' },
    },
    {
      name: 'Farhana Yasmin',
      email: 'farhana.alumni@gmail.com',
      regNo: '2016831008',
      session: '2016-17',
      type: 'alumni',
      approved: true,
      isMember: true,
      memberId: 'SWE-ALM-0016',
      role: 'user',
      company: 'Google',
      jobRole: 'Software Engineer',
      location: 'London, UK',
      domain: 'Software',
      openToMentor: true,
      bio: 'Working on Cloud Infrastructure. Happy to review CVs for SUST SWE students.',
      skills: ['Distributed Systems', 'Go', 'Kubernetes', 'Interview Prep'],
      links: { linkedin: 'farhana-yasmin-swe', github: 'farhana-y' },
    },
    {
      name: 'Sajid Hossain',
      email: 'sajid.alumni@gmail.com',
      regNo: '2017831024',
      session: '2017-18',
      type: 'alumni',
      approved: true,
      isMember: true,
      memberId: 'SWE-ALM-0017',
      role: 'user',
      company: 'Brain Station 23',
      jobRole: 'Senior Software Engineer',
      location: 'Dhaka, Bangladesh',
      domain: 'ML/AI',
      openToMentor: true,
      bio: 'ML engineer & SUST SWE alumnus. Reach out for thesis or internship guidance.',
      skills: ['Python', 'PyTorch', 'LLMs', 'MLOps'],
      links: { linkedin: 'sajid-hossain-ml', github: 'sajid-swe' },
    },
    {
      name: 'Mehedi Hasan (Pending Alumni)',
      email: 'mehedi.pending@gmail.com',
      regNo: '2018831031',
      session: '2018-19',
      type: 'alumni',
      approved: false,
      isMember: false,
      memberId: null,
      role: 'user',
      company: 'Pathao',
      jobRole: 'Backend Engineer',
      location: 'Dhaka, Bangladesh',
      domain: 'Software',
      openToMentor: true,
      bio: 'Waiting for admin verification to join the alumni directory.',
      skills: ['Node.js', 'PostgreSQL', 'Redis'],
      links: { linkedin: 'mehedi-hasan-swe' },
    },
  ];

  const uidByEmail = {};
  for (const u of users) {
    const res = await query(
      `INSERT INTO users
         (name, email, password_hash, email_verified, reg_no, session, type, approved,
          is_member, member_id, role, company, job_role, location, domain, open_to_mentor,
          bio, skills, links, onboarding_complete)
       VALUES ($1,$2,$3,TRUE,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15,$16,$17,$18::jsonb,TRUE)
       ON CONFLICT (email) DO UPDATE SET name = EXCLUDED.name
       RETURNING uid`,
      [
        u.name,
        u.email,
        defaultHash,
        u.regNo,
        u.session,
        u.type,
        u.approved,
        u.isMember,
        u.memberId,
        u.role,
        u.company || '',
        u.jobRole || '',
        u.location || '',
        u.domain || '',
        Boolean(u.openToMentor),
        u.bio || '',
        u.skills || [],
        JSON.stringify(u.links || {}),
      ],
    );
    uidByEmail[u.email] = res.rows[0].uid;
  }

  // Advance member_id_seq past seeded IDs
  await query("SELECT setval('member_id_seq', GREATEST(10, (SELECT last_value FROM member_id_seq)))");

  // 2. Seed Posts (only if table is empty)
  const postCount = await query('SELECT COUNT(*)::int AS c FROM posts');
  if (postCount.rows[0].c === 0) {
    const p1 = await query(
      `INSERT INTO posts (author_id, as_society, text, link_url, status, pinned)
       VALUES ($1, TRUE, $2, $3, 'live', TRUE) RETURNING id`,
      [
        uidByEmail['shahin.gs@student.sust.edu'],
        'Welcome to the official SUST SWE Society app! Stay updated with department notices, upcoming workshops, academic calendar, and connect directly with our global SWE alumni network.',
        'https://www.sust.edu/d/swe',
      ],
    );
    await query(
      `INSERT INTO posts (author_id, as_society, text, status, pinned)
       VALUES ($1, FALSE, $2, 'live', FALSE)`,
      [
        uidByEmail['farhana.alumni@gmail.com'],
        'Hi juniors! I am hosting a free 1-hour CV & System Design review session for 3rd and 4th year SUST SWE students next Friday. Connect with me on LinkedIn from the Alumni tab!',
      ],
    );
    await query(
      `INSERT INTO posts (author_id, as_society, text, status, pinned)
       VALUES ($1, FALSE, $2, 'pending', FALSE)`,
      [
        uidByEmail['nadia@student.sust.edu'],
        'Anyone interested in forming a study group for SWE 250 / Mobile App Dev? Let us meet at IICT Lab 2 tomorrow at 3 PM.',
      ],
    );
    await query(
      `INSERT INTO comments (post_id, author_id, text)
       VALUES ($1, $2, 'So excited to have all SWE students and alumni in one place!')`,
      [p1.rows[0].id, uidByEmail['nadia@student.sust.edu']],
    );
  }

  // 3. Seed Committee Members
  const commCount = await query('SELECT COUNT(*)::int AS c FROM committee_members');
  if (commCount.rows[0].c === 0) {
    const members = [
      [uidByEmail['advisor@sust.edu'], 'Dr. Mahmudul Hasan', 'Faculty Advisor', 'Leadership', 'Faculty', 1, ['Advises Executive Committee', 'Handles confidential student concerns'], 'advisor@sust.edu'],
      [uidByEmail['tanvir.president@student.sust.edu'], 'Tanvir Rahman', 'President', 'Leadership', '2020-21', 2, ['Leads society initiatives', 'Coordinates with SWE department'], 'tanvir.president@student.sust.edu'],
      [uidByEmail['shahin.gs@student.sust.edu'], 'Shahin Ahmed', 'General Secretary', 'Leadership', '2021-22', 3, ['Manages society operations', 'Oversees events and grievances'], 'shahin.gs@student.sust.edu'],
      [null, 'Nusrat Jahan', 'Treasurer', 'Secretaries', '2021-22', 4, ['Collects ৳1,000 membership fees', 'Maintains society budget'], 'treasurer@student.sust.edu'],
      [null, 'Arifur Rahman', 'Event Secretary', 'Secretaries', '2022-23', 5, ['Organizes hackathons, seminars, and alumni talks'], 'events@student.sust.edu'],
    ];
    for (const m of members) {
      await query(
        `INSERT INTO committee_members
           (user_id, name, role_title, group_name, session, sort_order, responsibilities, email)
         VALUES ($1,$2,$3,$4,$5,$6,$7,$8)`,
        m,
      );
    }
  }

  // 4. Seed Events
  const evCount = await query('SELECT COUNT(*)::int AS c FROM events');
  if (evCount.rows[0].c === 0) {
    const now = Date.now();
    await query(
      `INSERT INTO events (title, start_at, venue, organizer, description, register_url, created_by)
       VALUES
         ($1, $2, 'IICT Gallery 2, SUST', 'SUST SWE Society', 'Annual 24-hour department hackathon for all SWE batches. Form teams of 3 and build real-world software solutions.', 'https://forms.gle/sust-swe-hackathon', $5),
         ($3, $4, 'Online (Google Meet)', 'Alumni Relations Cell', 'Interactive Q&A with SWE alumni working at Google, Meta, and top local tech companies covering internships and global careers.', 'https://forms.gle/swe-alumni-talk', $5),
         ('SWE Freshers Orientation 2025', $6, 'Central Auditorium, SUST', 'SUST SWE Society', 'Welcoming the newest SWE batch with department intro, lab tour, and society showcase.', NULL, $5)`,
      [
        'SUST SWE Hackathon 2026',
        new Date(now + 5 * 86400000).toISOString(),
        'Alumni Career & Mentorship Talk',
        new Date(now + 12 * 86400000).toISOString(),
        uidByEmail['shahin.gs@student.sust.edu'],
        new Date(now - 30 * 86400000).toISOString(),
      ],
    );
  }

  // 5. Seed Academic Calendar
  const calCount = await query('SELECT COUNT(*)::int AS c FROM calendar_entries');
  if (calCount.rows[0].c === 0) {
    const now = Date.now();
    const d = (days) => new Date(now + days * 86400000).toISOString().slice(0, 10);
    await query(
      `INSERT INTO calendar_entries (entry_date, title, category, source_url, created_by)
       VALUES
         ($1, 'SWE 250 Project Presentation & Demo', 'deadline', 'https://www.sust.edu/d/swe', $5),
         ($2, 'SUST SWE Hackathon 2026', 'society', 'https://www.sust.edu/d/swe', $5),
         ($3, 'Semester Final Examinations Begin', 'exam', 'https://www.sust.edu/d/swe', $5),
         ($4, 'Victory Day — University Holiday', 'holiday', 'https://www.sust.edu/d/swe', $5)`,
      [d(2), d(5), d(18), d(4), uidByEmail['shahin.gs@student.sust.edu']],
    );
  }

  // 6. Seed Achievement Wall
  const achCount = await query('SELECT COUNT(*)::int AS c FROM achievements');
  if (achCount.rows[0].c === 0) {
    await query(
      `INSERT INTO achievements (title, people, category, achieved_date, description, status, featured, submitted_by)
       VALUES
         ('Champion — National Collegiate Programming Contest (NCPC)', 'Team SUST_SWE_Zero (Batch 2020-21)', 'contest', '2026-10-15', 'Secured 1st place among 140+ university teams nationwide.', 'live', TRUE, $1),
         ('Best Paper Award — IEEE ICCIT', 'Nadia Islam & Dr. Mahmudul Hasan', 'research', '2026-09-20', 'Recognized for automated static analysis research in Flutter apps.', 'live', FALSE, $2),
         ('Software Engineer Offer at Google London', 'Farhana Yasmin (Batch 2016-17)', 'job', '2026-08-01', 'Joined Google Cloud Infrastructure team.', 'live', FALSE, $1)`,
      [uidByEmail['shahin.gs@student.sust.edu'], uidByEmail['nadia@student.sust.edu']],
    );
  }

  // 7. Seed one sample Anonymous Concern for tracking demo
  await query(
    `INSERT INTO complaints (tracking_code, route, category, text, status, response)
     VALUES ('SWE-DEMO-2026', 'society', 'Facilities', 'Projector in IICT Room 304 flickers during afternoon lectures.', 'under_review', 'Reported to IICT technical staff; replacement scheduled this week.')
     ON CONFLICT (tracking_code) DO NOTHING`,
  );

  console.log('PostgreSQL demo data seeded successfully.');
}

seed()
  .catch((err) => {
    console.error('Seed failed:', err);
    process.exitCode = 1;
  })
  .finally(async () => {
    await pool.end();
  });
