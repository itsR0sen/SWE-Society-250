import '../models/models.dart';

class SeedData {
  SeedData._();
  static final _now = DateTime.now();

  static List<AppUser> users() => const [
        AppUser(uid: 'demo_me', name: 'Shahin Ahmed', email: 'shahin@student.sust.edu', regNo: '2021831042', session: '2021-22', isMember: true, memberId: 'SWE-2026-0042', role: UserRole.gs, bio: '3rd year SWE student building mobile and distributed systems.', skills: ['Flutter', 'Dart', 'Firebase', 'C++'], links: SocialLinks(linkedin: 'shahin-ahmed-swe', github: 'shahin-swe', facebook: 'shahin.sust', codeforces: 'shahin_sust'), onboardingComplete: true),
        AppUser(uid: 'user_advisor', name: 'Dr. Mahmudul Hasan', email: 'mhasan-swe@sust.edu', regNo: 'FAC-SWE-01', session: 'Faculty', isMember: true, memberId: 'SWE-FAC-0001', role: UserRole.advisor, bio: 'Faculty Advisor, SUST SWE Society. Associate Professor, IICT.', links: SocialLinks(linkedin: 'dr-mahmudul-hasan-sust'), onboardingComplete: true),
        AppUser(uid: 'user_president', name: 'Tanvir Rahman', email: 'tanvir@student.sust.edu', regNo: '2020831011', session: '2020-21', isMember: true, memberId: 'SWE-2026-0001', role: UserRole.committee, bio: 'President, SUST SWE Society 2025-26.', skills: ['Go', 'Backend', 'Docker'], links: SocialLinks(linkedin: 'tanvir-rahman-swe', github: 'tanvir-sust'), onboardingComplete: true),
        AppUser(uid: 'user_student_22', name: 'Nadia Islam', email: 'nadia@student.sust.edu', regNo: '2022831019', session: '2022-23', isMember: true, memberId: 'SWE-2026-0088', bio: 'Competitive programmer and UI/UX enthusiast.', skills: ['C++', 'Algorithms', 'Figma'], links: SocialLinks(github: 'nadia-islam', codeforces: 'nadia_cf'), onboardingComplete: true),
        AppUser(uid: 'user_unpaid', name: 'Rafiul Karim', email: 'rafiul@student.sust.edu', regNo: '2023831055', session: '2023-24', bio: 'First year SWE student exploring web and mobile.', links: SocialLinks(github: 'rafiul-karim'), onboardingComplete: true),
        AppUser(uid: 'alumni_1', name: 'Farhana Yasmin', email: 'farhana.yasmin@gmail.com', regNo: '2016831008', session: '2016-17', type: UserType.alumni, isMember: true, memberId: 'SWE-ALM-0016', company: 'Google', jobRole: 'Software Engineer', location: 'London, UK', domain: 'Software', openToMentor: true, bio: 'Cloud Infrastructure engineer. Happy to review CVs.', skills: ['Go', 'Kubernetes', 'Distributed Systems'], links: SocialLinks(linkedin: 'farhana-yasmin-swe', github: 'farhana-y'), onboardingComplete: true),
        AppUser(uid: 'alumni_2', name: 'Sajid Hossain', email: 'sajid@brainstation.com', regNo: '2018831024', session: '2018-19', type: UserType.alumni, isMember: true, memberId: 'SWE-ALM-0041', company: 'Brain Station 23', jobRole: 'Senior Software Engineer', location: 'Dhaka, Bangladesh', domain: 'Software', openToMentor: true, bio: 'Mobile lead. Reach out for internship referrals.', skills: ['Flutter', 'Android', 'CI/CD'], links: SocialLinks(linkedin: 'sajid-hossain-bs23', github: 'sajid-swe'), onboardingComplete: true),
        AppUser(uid: 'alumni_3', name: 'Mehedi Hasan Nabil', email: 'nabil.ml@gmail.com', regNo: '2017831033', session: '2017-18', type: UserType.alumni, isMember: true, memberId: 'SWE-ALM-0029', company: 'TU Munich', jobRole: 'PhD Researcher', location: 'Munich, Germany', domain: 'Research', bio: 'LLM evaluation and software verification.', links: SocialLinks(linkedin: 'mehedi-nabil'), onboardingComplete: true),
        AppUser(uid: 'alumni_pending', name: 'Tasnim Akter', email: 'tasnim.swe19@gmail.com', regNo: '2019831014', session: '2019-20', type: UserType.alumni, approved: false, company: 'Enosis Solutions', jobRole: 'Software Engineer', location: 'Dhaka, Bangladesh', domain: 'Software', openToMentor: true, onboardingComplete: true),
      ];

  static List<CommitteeMember> committee() => const [
        CommitteeMember(id: 'cm_1', uid: 'user_advisor', name: 'Dr. Mahmudul Hasan', roleTitle: 'Faculty Advisor', session: 'Faculty · IICT', order: 1, responsibilities: ['Provides academic and administrative oversight', 'Reviews escalated and advisor-only anonymous concerns', 'Coordinates official department calendar'], email: 'mhasan-swe@sust.edu', links: SocialLinks(linkedin: 'dr-mahmudul-hasan-sust')),
        CommitteeMember(id: 'cm_2', uid: 'user_president', name: 'Tanvir Rahman', roleTitle: 'President', session: '2020-21', order: 2, responsibilities: ['Leads the executive committee and represents SUST SWE Society', 'Approves annual budget, flagship events, and partnerships'], email: 'tanvir@student.sust.edu', links: SocialLinks(linkedin: 'tanvir-rahman-swe', github: 'tanvir-sust')),
        CommitteeMember(id: 'cm_3', uid: 'demo_me', name: 'Shahin Ahmed', roleTitle: 'General Secretary', session: '2021-22', order: 3, responsibilities: ['Runs weekly committee meetings and official correspondence', 'Reviews society-route anonymous concerns with the Advisor'], email: 'shahin@student.sust.edu', links: SocialLinks(linkedin: 'shahin-ahmed-swe', github: 'shahin-swe')),
        CommitteeMember(id: 'cm_4', name: 'Ariful Islam', roleTitle: 'Treasurer', session: '2021-22', order: 4, responsibilities: ['Verifies ৳1,000 membership payments and member records', 'Maintains society accounts and semester summaries'], email: 'ariful@student.sust.edu'),
        CommitteeMember(id: 'cm_5', uid: 'user_student_22', name: 'Nadia Islam', roleTitle: 'Tech & Publication Secretary', group: 'Secretaries', session: '2022-23', order: 5, responsibilities: ['Maintains digital platforms and moderates feed posts', 'Organizes workshops, contests, and hackathon logistics'], email: 'nadia@student.sust.edu', links: SocialLinks(github: 'nadia-islam')),
      ];

  static List<PostItem> posts() => [
        PostItem(id: 'post_pinned', authorId: 'user_president', authorName: 'SUST SWE Society', authorSession: 'Official', asSociety: true, text: 'SWE Society General Meeting — Room 304, IICT. Sunday · 4:00 PM · All batches welcome.', status: PostStatus.live, pinned: true, reactionCounts: const {ReactionType.like: 42, ReactionType.celebrate: 18, ReactionType.insightful: 9}, commentCount: 2, createdAt: _now.subtract(const Duration(hours: 6))),
        PostItem(id: 'post_bangla', authorId: 'demo_me', authorName: 'SUST SWE Society', authorSession: 'Official', asSociety: true, text: 'আগামী শুক্রবার SUST SWE Hackathon 2026 এর রেজিস্ট্রেশন শেষ হবে। যারা এখনো টিম সাবমিট করোনি, Events ট্যাব থেকে ফর্ম লিংক দেখে দ্রুত পূরণ করে ফেলো।', linkUrl: 'https://forms.gle/sust-swe-hackathon-2026', status: PostStatus.live, reactionCounts: const {ReactionType.like: 27, ReactionType.celebrate: 11, ReactionType.insightful: 4}, commentCount: 1, createdAt: _now.subtract(const Duration(hours: 3))),
        PostItem(id: 'post_student_1', authorId: 'user_student_22', authorName: 'Nadia Islam', authorSession: '2022-23', text: 'Weekend Dynamic Programming practice session for 2023-24 and 2024-25 batches at IICT Lab 2, Saturday 10:00 AM.', status: PostStatus.live, reactionCounts: const {ReactionType.like: 19, ReactionType.celebrate: 3, ReactionType.insightful: 14}, commentCount: 1, createdAt: _now.subtract(const Duration(hours: 14))),
        PostItem(id: 'post_pending_1', authorId: 'user_student_22', authorName: 'Nadia Islam', authorSession: '2022-23', text: 'Looking for 2 teammates from SWE 2022-23 or 2023-24 for the upcoming ICPC preliminary team formation.', status: PostStatus.pending, createdAt: _now.subtract(const Duration(minutes: 45))),
      ];

  static Map<String, List<CommentItem>> comments() => {
        'post_pinned': [
          CommentItem(id: 'c1', authorId: 'alumni_2', authorName: 'Sajid Hossain', text: 'Great to have the alumni directory finally.', createdAt: _now.subtract(const Duration(hours: 4))),
          CommentItem(id: 'c2', authorId: 'demo_me', authorName: 'Shahin Ahmed', text: 'Thank you bhaiya! Share mentorship openings anytime.', parentId: 'c1', createdAt: _now.subtract(const Duration(hours: 3))),
        ],
        'post_bangla': [CommentItem(id: 'c3', authorId: 'user_unpaid', authorName: 'Rafiul Karim', text: 'ভাইয়া, ৩ জনের টিম কি করা যাবে?', createdAt: _now.subtract(const Duration(hours: 2)))],
        'post_student_1': [CommentItem(id: 'c4', authorId: 'user_unpaid', authorName: 'Rafiul Karim', text: 'Count me in!', createdAt: _now.subtract(const Duration(hours: 8)))],
      };

  static List<EventItem> events() => [
        EventItem(id: 'ev_1', title: 'SUST SWE Hackathon 2026', startAt: _now.add(const Duration(days: 5, hours: 3)), venue: 'IICT Gallery & Lab 1–3', organizer: 'SUST SWE Society', description: 'A 24-hour product-building sprint for SUST SWE teams of 3–4.', registerUrl: 'https://forms.gle/sust-swe-hackathon-2026'),
        EventItem(id: 'ev_2', title: 'Alumni Career & System Design Talk', startAt: _now.add(const Duration(days: 11, hours: 5)), venue: 'IICT Room 329', organizer: 'Tech & Publication Wing', description: 'Backend scaling, CV reviews, and internship prep with SWE alumni.'),
        EventItem(id: 'ev_3', title: 'SWE Fresher Orientation 2025-26', startAt: _now.subtract(const Duration(days: 18)), venue: 'Mini Auditorium, SUST', organizer: 'SUST SWE Society', description: 'Welcome session introducing curriculum, labs, and society membership.'),
      ];

  static List<CalendarEntry> calendar() => [
        CalendarEntry(id: 'cal_1', date: _now.add(const Duration(days: 3)), title: 'Course registration deadline', category: CalendarCategory.deadline, sourceUrl: 'https://www.sust.edu/d/swe'),
        CalendarEntry(id: 'cal_2', date: _now.add(const Duration(days: 5)), title: 'SUST SWE Hackathon 2026', category: CalendarCategory.society, sourceUrl: 'https://www.sust.edu/d/swe'),
        CalendarEntry(id: 'cal_3', date: _now.add(const Duration(days: 14)), title: 'Public holiday: Victory Day', category: CalendarCategory.holiday, sourceUrl: 'https://www.sust.edu/d/swe'),
        CalendarEntry(id: 'cal_4', date: _now.add(const Duration(days: 26)), title: 'Midterm examination week begins', category: CalendarCategory.exam, sourceUrl: 'https://www.sust.edu/d/swe'),
      ];

  static List<AchievementItem> achievements() => [
        AchievementItem(id: 'ach_1', title: 'Champion — NCPC 2025', people: 'SUST_BinaryBears (Tanvir, Nadia, Fahim)', category: AchievementCategory.contest, date: _now.subtract(const Duration(days: 25)), description: 'Solved 9/11 problems to secure 1st place among 180 university teams.', status: PostStatus.live, featured: true, submittedBy: 'user_president'),
        AchievementItem(id: 'ach_2', title: 'Paper accepted at IEEE ICSE Workshop', people: 'Mehedi Hasan Nabil & Dr. Mahmudul Hasan', category: AchievementCategory.research, date: _now.subtract(const Duration(days: 48)), status: PostStatus.live, submittedBy: 'alumni_3'),
        AchievementItem(id: 'ach_3', title: 'Runner-up — BUET CSE Fest Hackathon', people: 'Team SUST_Refactor (Shahin, Ariful, Rafiul)', category: AchievementCategory.hackathon, date: _now.subtract(const Duration(days: 70)), status: PostStatus.live, submittedBy: 'demo_me'),
      ];

  static List<ComplaintItem> complaints() => [
        ComplaintItem(trackingCode: 'SWE-7K4P-92QX', route: ComplaintRoute.society, category: 'Facilities', text: 'IICT Lab 2 এর ৩টা পিসির মনিটর এবং এসি গত ২ সপ্তাহ ধরে কাজ করছে না।', status: ComplaintStatus.underReview, response: 'Submitted a maintenance requisition to the IICT lab officer.', createdAt: _now.subtract(const Duration(days: 2)), updatedAt: _now.subtract(const Duration(days: 1))),
        ComplaintItem(trackingCode: 'SWE-4M8N-31BZ', route: ComplaintRoute.society, category: 'Academic', text: 'Three course project deadlines fall on the exact same day next week.', status: ComplaintStatus.submitted, createdAt: _now.subtract(const Duration(days: 9)), updatedAt: _now.subtract(const Duration(days: 9))),
        ComplaintItem(trackingCode: 'SWE-9R2T-65VW', route: ComplaintRoute.advisor, category: 'Society management', text: 'Volunteer selection felt opaque. Please publish an open sign-up form next time.', status: ComplaintStatus.escalated, response: 'Received by Faculty Advisor for next committee review.', createdAt: _now.subtract(const Duration(days: 4)), updatedAt: _now.subtract(const Duration(days: 1))),
      ];

  static List<MembershipPayment> payments() => [
        MembershipPayment(trxId: 'BKS92K4P10', uid: 'user_unpaid', userName: 'Rafiul Karim', regNo: '2023831055', method: 'bKash', senderNumber: '01711-000123', createdAt: _now.subtract(const Duration(hours: 5))),
      ];

  static List<NotificationItem> notifications() => [
        NotificationItem(id: 'n1', uid: 'demo_me', text: 'Your membership is verified (SWE-2026-0042)', createdAt: _now.subtract(const Duration(hours: 2))),
        NotificationItem(id: 'n2', uid: 'demo_me', text: 'Nadia Islam sent a connection request', createdAt: _now.subtract(const Duration(hours: 5))),
        NotificationItem(id: 'n3', uid: 'demo_me', text: 'Your post was approved and is now live', read: true, createdAt: _now.subtract(const Duration(days: 1))),
      ];
}
