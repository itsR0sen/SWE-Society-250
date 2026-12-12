/**
 * Maps a PostgreSQL `users` row to a safe API response object.
 * Explicitly excludes `password_hash`.
 */
export function toPublicUser(row) {
  if (!row) return null;
  const links = row.links && typeof row.links === 'object' ? row.links : {};
  return {
    uid: row.uid,
    name: row.name,
    email: row.email,
    photoUrl: row.photo_url || '',
    regNo: row.reg_no || '',
    session: row.session || '',
    type: row.type,
    approved: Boolean(row.approved),
    isMember: Boolean(row.is_member),
    memberId: row.member_id || null,
    role: row.role,
    company: row.company || '',
    jobRole: row.job_role || '',
    location: row.location || '',
    domain: row.domain || '',
    openToMentor: Boolean(row.open_to_mentor),
    bio: row.bio || '',
    skills: Array.isArray(row.skills) ? row.skills : [],
    links: {
      linkedin: links.linkedin || '',
      github: links.github || '',
      facebook: links.facebook || '',
      instagram: links.instagram || '',
      codeforces: links.codeforces || '',
      portfolio: links.portfolio || '',
    },
    onboardingComplete: Boolean(row.onboarding_complete),
    emailVerified: Boolean(row.email_verified),
    authProvider: row.auth_provider || 'password',
    lastSignInAt: row.last_sign_in_at
      ? new Date(row.last_sign_in_at).toISOString()
      : null,
  };
}
