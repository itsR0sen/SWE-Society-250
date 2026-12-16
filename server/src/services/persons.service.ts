import type pg from 'pg';
import { z } from 'zod';
import { withTransaction } from '../db/pool.js';
import { hashPassword } from '../lib/crypto.js';
import {
  AppError,
  BadRequestError,
  ConflictError,
  ForbiddenError,
  NotFoundError,
  UnprocessableError,
} from '../lib/errors.js';
import type { Mailer } from '../lib/mailer.js';
import {
  classifyEmail,
  validateAlumniRegNo,
  type IdentitySettings,
  type PersonKind,
  type PersonRole,
  type UserStatus,
} from '../lib/identity.js';
import {
  buildCursorPage,
  decodeCursor,
  encodeCursor,
  parsePaginationQuery,
  type CursorPage,
} from '../lib/pagination.js';
import { nfcTrimmedString, uuidSchema } from '../lib/validation.js';
import { recordAuditLog, type DbQueryable } from './audit.service.js';
import { getPublicSettings } from './settings.service.js';

export type SocialLinks = {
  github?: string;
  linkedin?: string;
  website?: string;
  codeforces?: string;
};

export interface PersonSummary {
  id: string;
  fullName: string;
  kind: PersonKind;
  regNo: string | null;
  session: string | null;
  deptCode: string | null;
  designation: string;
  company: string;
  jobRole: string;
  location: string;
  domain: string;
  openToMentor: boolean;
  bio: string;
  skills: string[];
  photoUrl: string;
  isCommitteeMember: boolean;
  isPaidMember: boolean;
  memberCode: string | null;
  roles: PersonRole[];
}

export interface PersonDetail extends PersonSummary {
  links: SocialLinks;
  connectionStatus: 'pending' | 'accepted' | null;
  connectionPairId: string | null;
}

export interface AdminPerson extends PersonSummary {
  email: string | null;
  hasAccount: boolean;
  userStatus: UserStatus | null;
  isPrimaryAdmin: boolean;
  createdAt: string;
}

export interface CsvImportErrorItem {
  row: number;
  code: string;
  message: string;
}

export interface CsvImportPreviewItem {
  row: number;
  fullName: string;
  kind: PersonKind;
  email: string | null;
  regNo: string | null;
  action: 'create' | 'skip';
}

export interface CsvImportResult {
  dryRun: boolean;
  totalRows: number;
  validRows: number;
  errorCount: number;
  createdCount: number;
  skippedCount: number;
  errors: CsvImportErrorItem[];
  preview: CsvImportPreviewItem[];
}

interface PersonDbRow {
  id: string;
  full_name: string;
  kind: PersonKind;
  email: string | null;
  reg_no: string | null;
  session: string | null;
  dept_code: string | null;
  designation: string;
  company: string;
  job_role: string;
  location: string;
  domain: string;
  open_to_mentor: boolean;
  bio: string;
  skills: string[] | null;
  links: unknown;
  photo_url: string;
  created_at: Date | string;
  created_at_cursor?: string;
  is_committee_member: boolean;
  has_active_membership: boolean | null;
  member_code: string | null;
  roles: PersonRole[] | null;
  has_account: boolean;
  user_status: UserStatus | null;
  is_primary_admin: boolean;
}

const PERSON_SELECT_COLUMNS = `
  p.id,
  p.full_name,
  p.kind,
  p.email,
  p.reg_no,
  p.session,
  p.dept_code,
  p.designation,
  p.company,
  p.job_role,
  p.location,
  p.domain,
  p.open_to_mentor,
  p.bio,
  p.skills,
  p.links,
  p.photo_url,
  p.created_at,
  to_char(p.created_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"') AS created_at_cursor,
  EXISTS (
    SELECT 1
    FROM committee_members cm
    JOIN committee_terms ct ON ct.id = cm.term_id
    WHERE cm.person_id = p.id AND ct.status = 'active'
  ) AS is_committee_member,
  (m.status = 'active' AND (m.paid_until IS NULL OR m.paid_until >= CURRENT_DATE)) AS has_active_membership,
  m.member_code,
  COALESCE(
    (SELECT array_agg(pr.role ORDER BY pr.role)
     FROM person_roles pr
     WHERE pr.person_id = p.id),
    '{}'::text[]
  ) AS roles,
  (u.id IS NOT NULL) AS has_account,
  u.status AS user_status,
  EXISTS (
    SELECT 1 FROM society_state ss
    WHERE ss.id = 1 AND ss.primary_admin_person_id = p.id
  ) AS is_primary_admin
`;

const PERSON_FROM_CLAUSE = `
  FROM persons p
  LEFT JOIN users u ON u.person_id = p.id
  LEFT JOIN memberships m ON m.person_id = p.id
`;

function sanitizeSocialLinks(raw: unknown): SocialLinks {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) {
    return {};
  }
  const obj = raw as Record<string, unknown>;
  const out: SocialLinks = {};
  for (const key of ['github', 'linkedin', 'website', 'codeforces'] as const) {
    const val = obj[key];
    if (typeof val === 'string' && val.trim().length > 0) {
      out[key] = val.trim();
    }
  }
  return out;
}

function mapPersonSummary(row: PersonDbRow): PersonSummary {
  const isCommitteeMember = Boolean(row.is_committee_member);
  const isPaidMember = Boolean(row.has_active_membership) || isCommitteeMember;
  return {
    id: row.id,
    fullName: row.full_name,
    kind: row.kind,
    regNo: row.reg_no,
    session: row.session,
    deptCode: row.dept_code,
    designation: row.designation,
    company: row.company,
    jobRole: row.job_role,
    location: row.location,
    domain: row.domain,
    openToMentor: row.open_to_mentor,
    bio: row.bio,
    skills: row.skills ?? [],
    photoUrl: row.photo_url,
    isCommitteeMember,
    isPaidMember,
    memberCode: row.member_code,
    roles: (row.roles ?? []) as PersonRole[],
  };
}

function mapAdminPerson(row: PersonDbRow): AdminPerson {
  return {
    ...mapPersonSummary(row),
    email: row.email,
    hasAccount: Boolean(row.has_account),
    userStatus: row.user_status ?? null,
    isPrimaryAdmin: Boolean(row.is_primary_admin),
    createdAt:
      row.created_at instanceof Date
        ? row.created_at.toISOString()
        : new Date(row.created_at).toISOString(),
  };
}

async function getAdminPersonById(db: DbQueryable, personId: string): Promise<AdminPerson> {
  const res = await db.query<PersonDbRow>(
    `SELECT ${PERSON_SELECT_COLUMNS} ${PERSON_FROM_CLAUSE} WHERE p.id = $1`,
    [personId],
  );
  const row = res.rows[0];
  if (!row) {
    throw new NotFoundError('person_not_found', 'Person not found.');
  }
  return mapAdminPerson(row);
}

const directoryCursorSchema = z.object({
  fullName: z.string(),
  id: z.string().uuid(),
});

const adminPersonsCursorSchema = z.object({
  createdAt: z.string(),
  id: z.string().uuid(),
});

function escapeLike(raw: string): string {
  return raw.replace(/[\\%_]/g, '\\$&');
}

function parseOptionalBooleanQuery(raw: unknown, fieldName: string): boolean | undefined {
  if (raw === undefined || raw === '') return undefined;
  if (raw === true || raw === 'true') return true;
  if (raw === false || raw === 'false') return false;
  throw new BadRequestError('validation_error', `Query parameter "${fieldName}" must be a boolean.`);
}

export async function listDirectoryMembers(
  db: DbQueryable,
  query: Record<string, unknown>,
): Promise<CursorPage<PersonSummary>> {
  const { cursor, limit } = parsePaginationQuery(query);
  const q = typeof query.q === 'string' ? query.q.normalize('NFC').trim() : '';
  const session = typeof query.session === 'string' ? query.session.normalize('NFC').trim() : '';

  const conditions: string[] = [
    `p.kind = 'student'`,
    `(u.id IS NULL OR u.status = 'active')`,
  ];
  const params: unknown[] = [];

  if (q.length > 0) {
    params.push(`%${escapeLike(q)}%`);
    const idx = params.length;
    conditions.push(`(p.full_name ILIKE $${idx} OR COALESCE(p.reg_no, '') ILIKE $${idx} OR COALESCE(p.session, '') ILIKE $${idx})`);
  }

  if (session.length > 0) {
    params.push(session);
    conditions.push(`p.session = $${params.length}`);
  }

  if (cursor) {
    const decoded = decodeCursor(cursor, directoryCursorSchema);
    params.push(decoded.fullName, decoded.id);
    conditions.push(`(p.full_name, p.id) > ($${params.length - 1}, $${params.length}::uuid)`);
  }

  params.push(limit + 1);
  const res = await db.query<PersonDbRow>(
    `SELECT ${PERSON_SELECT_COLUMNS}
     ${PERSON_FROM_CLAUSE}
     WHERE ${conditions.join(' AND ')}
     ORDER BY p.full_name ASC, p.id ASC
     LIMIT $${params.length}`,
    params,
  );

  const items = res.rows.map(mapPersonSummary);
  return buildCursorPage(items, limit, (item) => ({
    fullName: item.fullName,
    id: item.id,
  }));
}

export async function listDirectoryAlumni(
  db: DbQueryable,
  query: Record<string, unknown>,
): Promise<CursorPage<PersonSummary>> {
  const { cursor, limit } = parsePaginationQuery(query);
  const q = typeof query.q === 'string' ? query.q.normalize('NFC').trim() : '';
  const session = typeof query.session === 'string' ? query.session.normalize('NFC').trim() : '';
  const domain = typeof query.domain === 'string' ? query.domain.normalize('NFC').trim() : '';
  const openToMentor = parseOptionalBooleanQuery(query.openToMentor, 'openToMentor');

  const conditions: string[] = [
    `p.kind = 'alumni'`,
    `(u.id IS NULL OR u.status = 'active')`,
  ];
  const params: unknown[] = [];

  if (q.length > 0) {
    params.push(`%${escapeLike(q)}%`);
    const idx = params.length;
    conditions.push(
      `(p.full_name ILIKE $${idx} OR COALESCE(p.reg_no, '') ILIKE $${idx} OR p.company ILIKE $${idx} OR p.job_role ILIKE $${idx} OR p.location ILIKE $${idx} OR p.domain ILIKE $${idx})`,
    );
  }

  if (session.length > 0) {
    params.push(session);
    conditions.push(`p.session = $${params.length}`);
  }

  if (domain.length > 0) {
    params.push(domain);
    conditions.push(`LOWER(p.domain) = LOWER($${params.length})`);
  }

  if (openToMentor !== undefined) {
    params.push(openToMentor);
    conditions.push(`p.open_to_mentor = $${params.length}`);
  }

  if (cursor) {
    const decoded = decodeCursor(cursor, directoryCursorSchema);
    params.push(decoded.fullName, decoded.id);
    conditions.push(`(p.full_name, p.id) > ($${params.length - 1}, $${params.length}::uuid)`);
  }

  params.push(limit + 1);
  const res = await db.query<PersonDbRow>(
    `SELECT ${PERSON_SELECT_COLUMNS}
     ${PERSON_FROM_CLAUSE}
     WHERE ${conditions.join(' AND ')}
     ORDER BY p.full_name ASC, p.id ASC
     LIMIT $${params.length}`,
    params,
  );

  const items = res.rows.map(mapPersonSummary);
  return buildCursorPage(items, limit, (item) => ({
    fullName: item.fullName,
    id: item.id,
  }));
}

export async function listDirectoryFaculty(
  db: DbQueryable,
  query: Record<string, unknown>,
): Promise<CursorPage<PersonSummary>> {
  const { cursor, limit } = parsePaginationQuery(query);
  const q = typeof query.q === 'string' ? query.q.normalize('NFC').trim() : '';
  const deptCode = typeof query.deptCode === 'string' ? query.deptCode.normalize('NFC').trim() : '';

  const conditions: string[] = [
    `p.kind = 'faculty'`,
    `(u.id IS NULL OR u.status = 'active')`,
  ];
  const params: unknown[] = [];

  if (q.length > 0) {
    params.push(`%${escapeLike(q)}%`);
    const idx = params.length;
    conditions.push(
      `(p.full_name ILIKE $${idx} OR p.designation ILIKE $${idx} OR COALESCE(p.dept_code, '') ILIKE $${idx})`,
    );
  }

  if (deptCode.length > 0) {
    params.push(deptCode.toLowerCase());
    conditions.push(`LOWER(COALESCE(p.dept_code, '')) = $${params.length}`);
  }

  if (cursor) {
    const decoded = decodeCursor(cursor, directoryCursorSchema);
    params.push(decoded.fullName, decoded.id);
    conditions.push(`(p.full_name, p.id) > ($${params.length - 1}, $${params.length}::uuid)`);
  }

  params.push(limit + 1);
  const res = await db.query<PersonDbRow>(
    `SELECT ${PERSON_SELECT_COLUMNS}
     ${PERSON_FROM_CLAUSE}
     WHERE ${conditions.join(' AND ')}
     ORDER BY p.full_name ASC, p.id ASC
     LIMIT $${params.length}`,
    params,
  );

  const items = res.rows.map(mapPersonSummary);
  return buildCursorPage(items, limit, (item) => ({
    fullName: item.fullName,
    id: item.id,
  }));
}

export async function getDirectoryPerson(
  db: DbQueryable,
  viewerPersonId: string,
  targetPersonId: string,
): Promise<PersonDetail> {
  const validId = uuidSchema.parse(targetPersonId);

  const res = await db.query<PersonDbRow>(
    `SELECT ${PERSON_SELECT_COLUMNS}
     ${PERSON_FROM_CLAUSE}
     WHERE p.id = $1`,
    [validId],
  );
  const row = res.rows[0];
  if (!row) {
    throw new NotFoundError('person_not_found', 'Person not found.');
  }

  let connectionStatus: 'pending' | 'accepted' | null = null;
  let connectionPairId: string | null = null;

  if (viewerPersonId !== validId) {
    const connRes = await db.query<{ pair_id: string; status: 'pending' | 'accepted' }>(
      `SELECT pair_id, status
       FROM connections
       WHERE (from_person_id = $1 AND to_person_id = $2)
          OR (from_person_id = $2 AND to_person_id = $1)`,
      [viewerPersonId, validId],
    );
    const conn = connRes.rows[0];
    if (conn) {
      connectionStatus = conn.status;
      connectionPairId = conn.pair_id;
    }
  }

  const summary = mapPersonSummary(row);
  const canSeeLinks =
    viewerPersonId === validId ||
    connectionStatus === 'accepted' ||
    summary.isCommitteeMember;

  return {
    ...summary,
    links: canSeeLinks ? sanitizeSocialLinks(row.links) : {},
    connectionStatus,
    connectionPairId,
  };
}

export async function listPersonsAdmin(
  db: DbQueryable,
  viewerRoles: readonly PersonRole[],
  query: Record<string, unknown>,
): Promise<CursorPage<AdminPerson>> {
  const isAdmin = viewerRoles.includes('admin');
  const isModerator = viewerRoles.includes('moderator');
  const pendingApproval = parseOptionalBooleanQuery(query.pendingApproval, 'pendingApproval');

  const statusParam = typeof query.status === 'string' ? query.status.trim() : undefined;
  const kindParam = typeof query.kind === 'string' ? query.kind.trim() : undefined;
  const roleParam = typeof query.role === 'string' ? query.role.trim() : undefined;

  if (!isAdmin) {
    if (!isModerator || pendingApproval !== true) {
      throw new ForbiddenError('forbidden', 'Admin privileges required.');
    }
  }

  if (kindParam !== undefined && !['student', 'faculty', 'alumni'].includes(kindParam)) {
    throw new BadRequestError('validation_error', 'Invalid kind filter.');
  }
  if (
    statusParam !== undefined &&
    !['unverified', 'pending_approval', 'active', 'suspended'].includes(statusParam)
  ) {
    throw new BadRequestError('validation_error', 'Invalid status filter.');
  }
  if (
    roleParam !== undefined &&
    roleParam !== '' &&
    !['admin', 'moderator', 'advisor'].includes(roleParam)
  ) {
    throw new BadRequestError('validation_error', 'Invalid role filter.');
  }

  const { cursor, limit } = parsePaginationQuery(query);
  const q = typeof query.q === 'string' ? query.q.normalize('NFC').trim() : '';

  const conditions: string[] = ['TRUE'];
  const params: unknown[] = [];

  if (q.length > 0) {
    params.push(`%${escapeLike(q)}%`);
    const idx = params.length;
    conditions.push(
      `(p.full_name ILIKE $${idx} OR COALESCE(p.email, '') ILIKE $${idx} OR COALESCE(p.reg_no, '') ILIKE $${idx} OR COALESCE(p.session, '') ILIKE $${idx} OR COALESCE(p.dept_code, '') ILIKE $${idx})`,
    );
  }

  if (kindParam) {
    params.push(kindParam);
    conditions.push(`p.kind = $${params.length}`);
  }

  if (statusParam) {
    params.push(statusParam);
    conditions.push(`u.status = $${params.length}`);
  }

  if (pendingApproval === true) {
    conditions.push(`u.status = 'pending_approval'`);
  } else if (pendingApproval === false) {
    conditions.push(`(u.id IS NULL OR u.status <> 'pending_approval')`);
  }

  if (roleParam) {
    params.push(roleParam);
    if (roleParam === 'admin') {
      conditions.push(
        `(EXISTS (SELECT 1 FROM person_roles pr WHERE pr.person_id = p.id AND pr.role = $${params.length}) OR EXISTS (SELECT 1 FROM society_state ss WHERE ss.id = 1 AND ss.primary_admin_person_id = p.id))`,
      );
    } else {
      conditions.push(
        `EXISTS (SELECT 1 FROM person_roles pr WHERE pr.person_id = p.id AND pr.role = $${params.length})`,
      );
    }
  }

  if (cursor) {
    const decoded = decodeCursor(cursor, adminPersonsCursorSchema);
    params.push(decoded.createdAt, decoded.id);
    conditions.push(
      `(p.created_at, p.id) < ($${params.length - 1}::timestamptz, $${params.length}::uuid)`,
    );
  }

  params.push(limit + 1);
  const res = await db.query<PersonDbRow>(
    `SELECT ${PERSON_SELECT_COLUMNS}
     ${PERSON_FROM_CLAUSE}
     WHERE ${conditions.join(' AND ')}
     ORDER BY p.created_at DESC, p.id DESC
     LIMIT $${params.length}`,
    params,
  );

  const hasMore = res.rows.length > limit;
  const pageRows = hasMore ? res.rows.slice(0, limit) : res.rows;
  const items = pageRows.map(mapAdminPerson);
  const lastRow = pageRows[pageRows.length - 1];
  const nextCursor =
    hasMore && lastRow !== undefined
      ? encodeCursor({
          createdAt: lastRow.created_at_cursor ?? mapAdminPerson(lastRow).createdAt,
          id: lastRow.id,
        })
      : null;

  return {
    items,
    nextCursor,
    hasMore,
  };
}

const createPersonSchema = z
  .object({
    fullName: nfcTrimmedString(2, 120),
    kind: z.enum(['student', 'faculty', 'alumni']),
    email: nfcTrimmedString(3, 254).nullable().optional(),
    regNo: z
      .string()
      .transform((v) => v.normalize('NFC').trim())
      .refine((v) => /^\d{10}$/.test(v), 'regNo must be a 10-digit number.')
      .nullable()
      .optional(),
    session: nfcTrimmedString(4, 20).nullable().optional(),
    deptCode: nfcTrimmedString(2, 10)
      .transform((v) => v.toLowerCase())
      .nullable()
      .optional(),
    designation: nfcTrimmedString(0, 120).optional(),
    company: nfcTrimmedString(0, 120).optional(),
    jobRole: nfcTrimmedString(0, 120).optional(),
    location: nfcTrimmedString(0, 120).optional(),
    domain: nfcTrimmedString(0, 120).optional(),
    openToMentor: z.boolean().optional(),
    bio: nfcTrimmedString(0, 300).optional(),
    skills: z.array(nfcTrimmedString(1, 40)).max(5).optional(),
  })
  .strict();

const updatePersonSchema = z
  .object({
    fullName: nfcTrimmedString(2, 120).optional(),
    kind: z.enum(['student', 'faculty', 'alumni']).optional(),
    email: nfcTrimmedString(3, 254).nullable().optional(),
    regNo: z
      .string()
      .transform((v) => v.normalize('NFC').trim())
      .refine((v) => /^\d{10}$/.test(v), 'regNo must be a 10-digit number.')
      .nullable()
      .optional(),
    session: nfcTrimmedString(4, 20).nullable().optional(),
    deptCode: nfcTrimmedString(2, 10)
      .transform((v) => v.toLowerCase())
      .nullable()
      .optional(),
    designation: nfcTrimmedString(0, 120).optional(),
    company: nfcTrimmedString(0, 120).optional(),
    jobRole: nfcTrimmedString(0, 120).optional(),
    location: nfcTrimmedString(0, 120).optional(),
    domain: nfcTrimmedString(0, 120).optional(),
    openToMentor: z.boolean().optional(),
    bio: nfcTrimmedString(0, 300).optional(),
    skills: z.array(nfcTrimmedString(1, 40)).max(5).optional(),
  })
  .strict();

function validateAndResolveKindFields(
  kind: PersonKind,
  input: {
    email?: string | null;
    regNo?: string | null;
    session?: string | null;
    deptCode?: string | null;
    designation?: string;
    company?: string;
    jobRole?: string;
    location?: string;
    domain?: string;
    openToMentor?: boolean;
  },
  settings: IdentitySettings,
): {
  email: string | null | undefined;
  regNo: string | null | undefined;
  session: string | null | undefined;
  deptCode: string | null | undefined;
} {
  if (kind === 'faculty') {
    if (
      (input.regNo !== undefined && input.regNo !== null) ||
      (input.session !== undefined && input.session !== null) ||
      input.company !== undefined ||
      input.jobRole !== undefined ||
      input.location !== undefined ||
      input.domain !== undefined ||
      input.openToMentor !== undefined
    ) {
      throw new UnprocessableError(
        'invalid_fields_for_kind',
        'Faculty records cannot include regNo, session, or alumni career fields.',
      );
    }

    let resolvedEmail = input.email;
    let resolvedDeptCode = input.deptCode;

    if (typeof input.email === 'string') {
      const classified = classifyEmail(input.email, settings);
      if (classified.kind !== 'faculty') {
        throw new UnprocessableError(
          'invalid_fields_for_kind',
          'Faculty email must be a valid SUST faculty email.',
        );
      }
      if (
        typeof input.deptCode === 'string' &&
        input.deptCode !== classified.deptCode
      ) {
        throw new UnprocessableError(
          'invalid_fields_for_kind',
          `deptCode "${input.deptCode}" does not match email department "${classified.deptCode}".`,
        );
      }
      resolvedEmail = classified.email;
      resolvedDeptCode = classified.deptCode;
    } else if (typeof input.deptCode === 'string') {
      const allowed = settings.facultyDeptCodes.map((c) => c.toLowerCase());
      if (!allowed.includes(input.deptCode)) {
        throw new UnprocessableError(
          'invalid_dept_code',
          `Faculty department code "${input.deptCode}" is not allowed.`,
        );
      }
    }

    return {
      email: resolvedEmail,
      regNo: input.regNo,
      session: input.session,
      deptCode: resolvedDeptCode,
    };
  }

  // student or alumni
  if (
    (input.deptCode !== undefined && input.deptCode !== null) ||
    input.designation !== undefined
  ) {
    throw new UnprocessableError(
      'invalid_fields_for_kind',
      `${kind} records cannot include deptCode or designation.`,
    );
  }

  if (
    kind === 'student' &&
    (input.company !== undefined ||
      input.jobRole !== undefined ||
      input.location !== undefined ||
      input.domain !== undefined ||
      input.openToMentor !== undefined)
  ) {
    throw new UnprocessableError(
      'invalid_fields_for_kind',
      'Student records cannot include alumni career fields.',
    );
  }

  let resolvedEmail = input.email;
  let resolvedRegNo = input.regNo;
  let resolvedSession = input.session;

  if (typeof input.email === 'string') {
    const classified = classifyEmail(input.email, settings);
    const validForKind =
      classified.kind === kind ||
      (kind === 'alumni' && classified.kind === 'student');
    if (!validForKind) {
      throw new UnprocessableError(
        'invalid_fields_for_kind',
        `Email "${classified.email}" classifies as "${classified.kind}", expected "${kind}".`,
      );
    }
    resolvedEmail = classified.email;

    if (kind === 'student' || kind === 'alumni') {
      if (typeof input.regNo === 'string' && input.regNo !== classified.regNo) {
        throw new UnprocessableError(
          'invalid_fields_for_kind',
          `regNo "${input.regNo}" does not match SUST email regNo "${classified.regNo}".`,
        );
      }
      if (typeof input.session === 'string' && input.session !== classified.session) {
        throw new UnprocessableError(
          'invalid_fields_for_kind',
          `session "${input.session}" does not match SUST email session "${classified.session}".`,
        );
      }
      resolvedRegNo = classified.regNo;
      resolvedSession = classified.session;
    }
  }

  if (typeof resolvedRegNo === 'string' && !(kind === 'student' && typeof resolvedEmail === 'string')) {
    const validated = validateAlumniRegNo(resolvedRegNo, settings);
    if (typeof resolvedSession === 'string' && resolvedSession !== validated.session) {
      throw new UnprocessableError(
        'invalid_session',
        `Provided session "${resolvedSession}" does not match registration number session "${validated.session}".`,
      );
    }
    resolvedRegNo = validated.regNo;
    if (resolvedSession === undefined || resolvedSession === null) {
      resolvedSession = validated.session;
    }
  }

  return {
    email: resolvedEmail,
    regNo: resolvedRegNo,
    session: resolvedSession,
    deptCode: input.deptCode,
  };
}

export async function createPerson(
  pool: pg.Pool,
  actorPersonId: string,
  rawBody: unknown,
): Promise<AdminPerson> {
  const data = createPersonSchema.parse(rawBody);
  const settings = await getPublicSettings(pool);
  const resolved = validateAndResolveKindFields(data.kind, data, settings);

  const createdId = await withTransaction(async (client) => {
    const insertRes = await client.query<{ id: string }>(
      `INSERT INTO persons (
         full_name, kind, email, reg_no, session, dept_code,
         designation, company, job_role, location, domain,
         open_to_mentor, bio, skills, created_by_person_id
       ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15)
       RETURNING id`,
      [
        data.fullName,
        data.kind,
        resolved.email ?? null,
        data.kind === 'faculty' ? null : (resolved.regNo ?? null),
        data.kind === 'faculty' ? null : (resolved.session ?? null),
        data.kind === 'faculty' ? (resolved.deptCode ?? null) : null,
        data.kind === 'faculty' ? (data.designation ?? '') : '',
        data.kind === 'alumni' ? (data.company ?? '') : '',
        data.kind === 'alumni' ? (data.jobRole ?? '') : '',
        data.kind === 'alumni' ? (data.location ?? '') : '',
        data.kind === 'alumni' ? (data.domain ?? '') : '',
        data.kind === 'alumni' ? (data.openToMentor ?? false) : false,
        data.bio ?? '',
        data.skills ?? [],
        actorPersonId,
      ],
    );
    const id = insertRes.rows[0]?.id;
    if (!id) {
      throw new Error('Failed to create person.');
    }

    await recordAuditLog(client, {
      actorPersonId,
      action: 'person.create',
      targetType: 'person',
      targetId: id,
      metadata: { kind: data.kind, email: resolved.email ?? null, regNo: resolved.regNo ?? null },
    });

    return id;
  }, pool);

  return getAdminPersonById(pool, createdId);
}

export async function updatePerson(
  pool: pg.Pool,
  actorPersonId: string,
  personId: string,
  rawBody: unknown,
): Promise<AdminPerson> {
  const validId = uuidSchema.parse(personId);
  const data = updatePersonSchema.parse(rawBody);
  const settings = await getPublicSettings(pool);

  await withTransaction(async (client) => {
    const existingRes = await client.query<{
      id: string;
      full_name: string;
      kind: PersonKind;
      email: string | null;
      reg_no: string | null;
      session: string | null;
      dept_code: string | null;
      designation: string;
      company: string;
      job_role: string;
      location: string;
      domain: string;
      open_to_mentor: boolean;
      bio: string;
      skills: string[];
    }>(
      `SELECT id, full_name, kind, email, reg_no, session, dept_code,
              designation, company, job_role, location, domain,
              open_to_mentor, bio, skills
       FROM persons
       WHERE id = $1
       FOR UPDATE`,
      [validId],
    );
    const existing = existingRes.rows[0];
    if (!existing) {
      throw new NotFoundError('person_not_found', 'Person not found.');
    }

    const effectiveKind = data.kind ?? existing.kind;

    if (existing.kind === 'faculty' && effectiveKind !== 'faculty') {
      const advisorRes = await client.query<{ role: string }>(
        `SELECT role FROM person_roles WHERE person_id = $1 AND role = 'advisor'`,
        [validId],
      );
      if (advisorRes.rows.length > 0) {
        throw new UnprocessableError(
          'advisor_must_be_faculty',
          'Cannot change kind away from faculty while person holds advisor role.',
        );
      }
    }

    const resolved = validateAndResolveKindFields(effectiveKind, data, settings);

    const userRes = await client.query<{ id: string }>(
      `SELECT id FROM users WHERE person_id = $1 FOR UPDATE`,
      [validId],
    );
    const hasAccount = userRes.rows.length > 0;

    if (data.email === null && hasAccount) {
      throw new UnprocessableError(
        'email_required_for_account',
        'Cannot remove email from a person who already has a user account.',
      );
    }

    const nextEmail = resolved.email !== undefined ? resolved.email : existing.email;
    let nextRegNo = resolved.regNo !== undefined ? resolved.regNo : existing.reg_no;
    let nextSession = resolved.session !== undefined ? resolved.session : existing.session;
    let nextDeptCode = resolved.deptCode !== undefined ? resolved.deptCode : existing.dept_code;
    let nextDesignation = data.designation !== undefined ? data.designation : existing.designation;
    let nextCompany = data.company !== undefined ? data.company : existing.company;
    let nextJobRole = data.jobRole !== undefined ? data.jobRole : existing.job_role;
    let nextLocation = data.location !== undefined ? data.location : existing.location;
    let nextDomain = data.domain !== undefined ? data.domain : existing.domain;
    let nextOpenToMentor = data.openToMentor !== undefined ? data.openToMentor : existing.open_to_mentor;

    if (effectiveKind === 'faculty') {
      nextRegNo = null;
      nextSession = null;
      nextCompany = '';
      nextJobRole = '';
      nextLocation = '';
      nextDomain = '';
      nextOpenToMentor = false;
    } else if (effectiveKind === 'student') {
      nextDeptCode = null;
      nextDesignation = '';
      nextCompany = '';
      nextJobRole = '';
      nextLocation = '';
      nextDomain = '';
      nextOpenToMentor = false;
    } else {
      nextDeptCode = null;
      nextDesignation = '';
    }

    if (nextEmail !== null) {
      const classified = classifyEmail(nextEmail, settings);
      if (classified.kind !== effectiveKind) {
        throw new UnprocessableError(
          'invalid_fields_for_kind',
          `Person email "${nextEmail}" does not match kind "${effectiveKind}".`,
        );
      }
    }

    await client.query(
      `UPDATE persons
       SET full_name = $1,
           kind = $2,
           email = $3,
           reg_no = $4,
           session = $5,
           dept_code = $6,
           designation = $7,
           company = $8,
           job_role = $9,
           location = $10,
           domain = $11,
           open_to_mentor = $12,
           bio = $13,
           skills = $14
       WHERE id = $15`,
      [
        data.fullName ?? existing.full_name,
        effectiveKind,
        nextEmail,
        nextRegNo,
        nextSession,
        nextDeptCode,
        nextDesignation,
        nextCompany,
        nextJobRole,
        nextLocation,
        nextDomain,
        nextOpenToMentor,
        data.bio ?? existing.bio,
        data.skills ?? existing.skills,
        validId,
      ],
    );

    if (hasAccount && nextEmail !== null && nextEmail !== existing.email) {
      await client.query(`UPDATE users SET email = $1 WHERE person_id = $2`, [nextEmail, validId]);
    }

    await recordAuditLog(client, {
      actorPersonId,
      action: 'person.update',
      targetType: 'person',
      targetId: validId,
      metadata: { updatedFields: Object.keys(data), effectiveKind },
    });
  }, pool);

  return getAdminPersonById(pool, validId);
}

const approveAlumniSchema = z
  .object({
    approved: z.boolean(),
  })
  .strict();

export async function approveAlumniPerson(
  pool: pg.Pool,
  actorPersonId: string,
  personId: string,
  rawBody: unknown,
): Promise<AdminPerson> {
  const validId = uuidSchema.parse(personId);
  const { approved } = approveAlumniSchema.parse(rawBody);

  await withTransaction(async (client) => {
    const personRes = await client.query<{
      id: string;
      kind: PersonKind;
      full_name: string;
    }>(
      `SELECT id, kind, full_name FROM persons WHERE id = $1 FOR UPDATE`,
      [validId],
    );
    const person = personRes.rows[0];
    if (!person) {
      throw new NotFoundError('person_not_found', 'Person not found.');
    }

    const userRes = await client.query<{
      id: string;
      email_verified: boolean;
      status: UserStatus;
    }>(
      `SELECT id, email_verified, status FROM users WHERE person_id = $1 FOR UPDATE`,
      [validId],
    );
    const user = userRes.rows[0];
    if (!user) {
      throw new UnprocessableError('user_not_found', 'This person does not have a registered account yet.');
    }

    const stateRes = await client.query<{ primary_admin_person_id: string | null }>(
      `SELECT primary_admin_person_id FROM society_state WHERE id = 1`,
    );
    const primaryAdminId = stateRes.rows[0]?.primary_admin_person_id ?? null;

    if (approved) {
      if (!user.email_verified) {
        throw new UnprocessableError(
          'email_not_verified',
          'Account email must be verified before approval.',
        );
      }
      await client.query(
        `UPDATE users
         SET status = 'active',
             approved_by_person_id = $1,
             approved_at = NOW()
         WHERE id = $2`,
        [actorPersonId, user.id],
      );
      await client.query(
        `INSERT INTO notifications (recipient_person_id, type, title, body, entity_type, entity_id)
         VALUES ($1, 'account_approved', 'Account Approved', 'Your SUST SWE Society account has been approved.', 'person', $1)`,
        [validId],
      );
    } else {
      if (validId === actorPersonId) {
        throw new ConflictError('cannot_suspend_self', 'You cannot reject or suspend your own account.');
      }
      if (primaryAdminId === validId) {
        throw new ConflictError('cannot_suspend_primary_admin', 'Cannot suspend the Primary Admin.');
      }
      await client.query(
        `UPDATE users
         SET status = 'suspended',
             token_version = token_version + 1
         WHERE id = $1`,
        [user.id],
      );
      await client.query(
        `UPDATE refresh_tokens
         SET revoked_at = COALESCE(revoked_at, NOW())
         WHERE user_id = $1 AND revoked_at IS NULL`,
        [user.id],
      );
    }

    await recordAuditLog(client, {
      actorPersonId,
      action: approved ? 'person.approve' : 'person.reject',
      targetType: 'person',
      targetId: validId,
      metadata: { approved },
    });
  }, pool);

  return getAdminPersonById(pool, validId);
}

const EXPECTED_CSV_HEADERS = [
  'full_name',
  'kind',
  'email',
  'reg_no',
  'session',
  'dept_code',
  'designation',
] as const;

const STUDENT_ALUMNI_CSV_HEADERS = [
  'full_name',
  'email',
  'reg_no',
  'session',
] as const;

const FACULTY_CSV_HEADERS = [
  'full_name',
  'email',
  'dept_code',
  'designation',
] as const;

const MAX_CSV_BYTES = 100 * 1024;
const MAX_CSV_ROWS = 500;

function parseCsvRows(rawCsv: string): string[][] {
  const input = rawCsv.replace(/^\uFEFF/, '');
  const rows: string[][] = [];
  let row: string[] = [];
  let field = '';
  let inQuotes = false;

  for (let i = 0; i < input.length; i += 1) {
    const ch = input[i]!;
    if (inQuotes) {
      if (ch === '"') {
        if (input[i + 1] === '"') {
          field += '"';
          i += 1;
        } else {
          inQuotes = false;
        }
      } else {
        field += ch;
      }
    } else if (ch === '"') {
      inQuotes = true;
    } else if (ch === ',') {
      row.push(field);
      field = '';
    } else if (ch === '\r') {
      if (input[i + 1] === '\n') {
        i += 1;
      }
      row.push(field);
      rows.push(row);
      row = [];
      field = '';
    } else if (ch === '\n') {
      row.push(field);
      rows.push(row);
      row = [];
      field = '';
    } else {
      field += ch;
    }
  }

  if (inQuotes) {
    throw new BadRequestError('invalid_csv', 'Unterminated quoted field in CSV.');
  }

  if (field.length > 0 || row.length > 0) {
    row.push(field);
    rows.push(row);
  }

  // Drop trailing/completely empty lines
  return rows.filter((r) => r.some((cell) => cell.trim().length > 0));
}

const csvBodySchema = z.object({ csv: z.string().min(1) }).strict();

interface PreparedImportRow {
  rowNum: number;
  fullName: string;
  kind: PersonKind;
  email: string | null;
  regNo: string | null;
  session: string | null;
  deptCode: string | null;
  designation: string;
  action: 'create' | 'skip';
}

export async function importPersonsCsv(
  pool: pg.Pool,
  actorPersonId: string,
  rawBody: unknown,
  isTextCsv: boolean,
  dryRun: boolean,
  targetKind?: PersonKind,
  mailer?: Mailer,
): Promise<CsvImportResult> {
  let csvText: string;
  if (isTextCsv) {
    if (typeof rawBody !== 'string' || rawBody.trim().length === 0) {
      throw new BadRequestError('invalid_csv', 'CSV body must be a non-empty text/csv payload.');
    }
    csvText = rawBody;
  } else {
    csvText = csvBodySchema.parse(rawBody).csv;
  }

  if (Buffer.byteLength(csvText, 'utf8') > MAX_CSV_BYTES) {
    throw new AppError(413, 'payload_too_large', 'CSV payload exceeds the 100 KB limit.');
  }

  const parsedRows = parseCsvRows(csvText);
  if (parsedRows.length === 0) {
    throw new BadRequestError('invalid_csv', 'CSV payload is empty.');
  }

  const expectedHeaders: readonly string[] =
    targetKind === 'faculty'
      ? FACULTY_CSV_HEADERS
      : targetKind === 'student' || targetKind === 'alumni'
        ? STUDENT_ALUMNI_CSV_HEADERS
        : EXPECTED_CSV_HEADERS;

  const headers = parsedRows[0]!.map((h) => h.normalize('NFC').trim());
  const headersMatch =
    headers.length === expectedHeaders.length &&
    expectedHeaders.every((expected, idx) => headers[idx] === expected);
  if (!headersMatch) {
    throw new BadRequestError(
      'invalid_csv_headers',
      `CSV headers must exactly match: ${expectedHeaders.join(',')}`,
    );
  }

  const dataRows = parsedRows.slice(1);
  if (dataRows.length > MAX_CSV_ROWS) {
    throw new BadRequestError(
      'too_many_rows',
      `CSV import supports at most ${MAX_CSV_ROWS} data rows per upload.`,
    );
  }

  const settings = await getPublicSettings(pool);
  const errors: CsvImportErrorItem[] = [];
  const preview: CsvImportPreviewItem[] = [];
  const preparedCreates: PreparedImportRow[] = [];

  const seenEmails = new Set<string>();
  const seenRegNos = new Set<string>();
  let skippedCount = 0;

  for (let i = 0; i < dataRows.length; i += 1) {
    const rowNum = i + 1;
    const cols = dataRows[i]!;
    if (cols.length !== expectedHeaders.length) {
      errors.push({
        row: rowNum,
        code: 'invalid_column_count',
        message: `Expected ${expectedHeaders.length} columns, got ${cols.length}.`,
      });
      continue;
    }

    let rawFullName: string;
    let rawKind: string;
    let rawEmail: string;
    let rawRegNo: string;
    let rawSession: string;
    let rawDeptCode: string;
    let rawDesignation: string;

    if (targetKind === 'student' || targetKind === 'alumni') {
      rawFullName = cols[0]!.normalize('NFC').trim();
      rawKind = targetKind;
      rawEmail = cols[1]!.normalize('NFC').trim();
      rawRegNo = cols[2]!.normalize('NFC').trim();
      rawSession = cols[3]!.normalize('NFC').trim();
      rawDeptCode = '';
      rawDesignation = '';
    } else if (targetKind === 'faculty') {
      rawFullName = cols[0]!.normalize('NFC').trim();
      rawKind = 'faculty';
      rawEmail = cols[1]!.normalize('NFC').trim();
      rawRegNo = '';
      rawSession = '';
      rawDeptCode = cols[2]!.normalize('NFC').trim().toLowerCase();
      rawDesignation = cols[3]!.normalize('NFC').trim();
    } else {
      rawFullName = cols[0]!.normalize('NFC').trim();
      rawKind = cols[1]!.normalize('NFC').trim().toLowerCase();
      rawEmail = cols[2]!.normalize('NFC').trim();
      rawRegNo = cols[3]!.normalize('NFC').trim();
      rawSession = cols[4]!.normalize('NFC').trim();
      rawDeptCode = cols[5]!.normalize('NFC').trim().toLowerCase();
      rawDesignation = cols[6]!.normalize('NFC').trim();
    }

    if (rawFullName.length < 2 || rawFullName.length > 120) {
      errors.push({
        row: rowNum,
        code: 'invalid_full_name',
        message: 'full_name must be between 2 and 120 characters.',
      });
      continue;
    }

    if (rawKind !== 'student' && rawKind !== 'faculty' && rawKind !== 'alumni') {
      errors.push({
        row: rowNum,
        code: 'invalid_kind',
        message: `kind must be student, faculty, or alumni (got "${rawKind}").`,
      });
      continue;
    }
    const kind = rawKind as PersonKind;

    try {
      const resolved = validateAndResolveKindFields(
        kind,
        {
          email: rawEmail !== '' ? rawEmail : undefined,
          regNo: rawRegNo !== '' ? rawRegNo : undefined,
          session: rawSession !== '' ? rawSession : undefined,
          deptCode: rawDeptCode !== '' ? rawDeptCode : undefined,
          designation: rawDesignation !== '' ? rawDesignation : undefined,
        },
        settings,
      );

      const finalEmail = resolved.email ?? null;
      const finalRegNo = kind === 'faculty' ? null : (resolved.regNo ?? null);
      const finalSession = kind === 'faculty' ? null : (resolved.session ?? null);
      const finalDeptCode = kind === 'faculty' ? (resolved.deptCode ?? null) : null;
      const finalDesignation = kind === 'faculty' ? rawDesignation : '';

      if (finalEmail && seenEmails.has(finalEmail)) {
        errors.push({
          row: rowNum,
          code: 'duplicate_in_csv',
          message: `Duplicate email "${finalEmail}" within CSV.`,
        });
        continue;
      }
      if (finalRegNo && seenRegNos.has(finalRegNo)) {
        errors.push({
          row: rowNum,
          code: 'duplicate_in_csv',
          message: `Duplicate reg_no "${finalRegNo}" within CSV.`,
        });
        continue;
      }

      if (finalEmail) seenEmails.add(finalEmail);
      if (finalRegNo) seenRegNos.add(finalRegNo);

      // Check existing DB matches
      const byEmailRes = finalEmail
        ? await pool.query<{ id: string; kind: PersonKind; email: string | null; reg_no: string | null }>(
            `SELECT id, kind, email, reg_no FROM persons WHERE email = $1`,
            [finalEmail],
          )
        : { rows: [] };
      const byRegRes = finalRegNo
        ? await pool.query<{ id: string; kind: PersonKind; email: string | null; reg_no: string | null }>(
            `SELECT id, kind, email, reg_no FROM persons WHERE reg_no = $1`,
            [finalRegNo],
          )
        : { rows: [] };

      const emailMatch = byEmailRes.rows[0];
      const regMatch = byRegRes.rows[0];

      if (emailMatch && regMatch && emailMatch.id !== regMatch.id) {
        errors.push({
          row: rowNum,
          code: 'identity_conflict',
          message: 'Email and reg_no match two different existing persons.',
        });
        continue;
      }

      const existing = emailMatch ?? regMatch;
      if (existing) {
        if (existing.kind !== kind) {
          errors.push({
            row: rowNum,
            code: 'kind_conflict',
            message: `Existing person has kind "${existing.kind}", conflicting with CSV kind "${kind}".`,
          });
          continue;
        }
        if (finalEmail && existing.email !== null && existing.email !== finalEmail) {
          errors.push({
            row: rowNum,
            code: 'email_conflict',
            message: `Existing person with reg_no "${finalRegNo}" has a different email.`,
          });
          continue;
        }
        if (finalRegNo && existing.reg_no !== null && existing.reg_no !== finalRegNo) {
          errors.push({
            row: rowNum,
            code: 'reg_no_conflict',
            message: `Existing person with email "${finalEmail}" has a different reg_no.`,
          });
          continue;
        }

        skippedCount += 1;
        preview.push({
          row: rowNum,
          fullName: rawFullName,
          kind,
          email: finalEmail,
          regNo: finalRegNo,
          action: 'skip',
        });
      } else {
        const prepared: PreparedImportRow = {
          rowNum,
          fullName: rawFullName,
          kind,
          email: finalEmail,
          regNo: finalRegNo,
          session: finalSession,
          deptCode: finalDeptCode,
          designation: finalDesignation,
          action: 'create',
        };
        preparedCreates.push(prepared);
        preview.push({
          row: rowNum,
          fullName: rawFullName,
          kind,
          email: finalEmail,
          regNo: finalRegNo,
          action: 'create',
        });
      }
    } catch (err) {
      if (err instanceof AppError) {
        errors.push({
          row: rowNum,
          code: err.code,
          message: err.message,
        });
      } else {
        errors.push({
          row: rowNum,
          code: 'invalid_row',
          message: 'Row validation failed.',
        });
      }
    }
  }

  let createdCount = 0;
  const accountsToNotify: Array<{ email: string; fullName: string; kind: PersonKind }> = [];

  if (!dryRun && preparedCreates.length > 0) {
    // Pre-hash initial passwords (full email prefix before '@') outside the DB transaction
    const passwordHashes = new Map<string, string>();
    for (const item of preparedCreates) {
      if (item.email) {
        const atIdx = item.email.indexOf('@');
        const prefix = atIdx > 0 ? item.email.slice(0, atIdx) : item.email;
        passwordHashes.set(item.email, await hashPassword(prefix));
      }
    }

    await withTransaction(async (client) => {
      for (const item of preparedCreates) {
        const personRes = await client.query<{ id: string }>(
          `INSERT INTO persons (
             full_name, kind, email, reg_no, session, dept_code, designation, created_by_person_id
           ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8)
           RETURNING id`,
          [
            item.fullName,
            item.kind,
            item.email,
            item.regNo,
            item.session,
            item.deptCode,
            item.designation,
            actorPersonId,
          ],
        );

        const newPersonId = personRes.rows[0]!.id;
        if (item.email) {
          const passwordHash = passwordHashes.get(item.email)!;
          await client.query(
            `INSERT INTO users (
               person_id, email, password_hash, email_verified, status, onboarding_complete,
               approved_by_person_id, approved_at
             ) VALUES ($1, $2, $3, TRUE, 'active', TRUE, $4, NOW())
             ON CONFLICT (email) DO NOTHING`,
            [newPersonId, item.email, passwordHash, actorPersonId],
          );
          accountsToNotify.push({
            email: item.email,
            fullName: item.fullName,
            kind: item.kind,
          });
        }
        createdCount += 1;
      }

      await recordAuditLog(client, {
        actorPersonId,
        action: 'persons.import',
        targetType: 'persons',
        targetId: 'csv_import',
        metadata: {
          totalRows: dataRows.length,
          createdCount,
          skippedCount,
          errorCount: errors.length,
          accountsCreated: accountsToNotify.length,
        },
      });
    }, pool);

    if (mailer && accountsToNotify.length > 0) {
      for (const acct of accountsToNotify) {
        try {
          await mailer.sendBulkAccountCreatedEmail({
            to: acct.email,
            fullName: acct.fullName,
            kind: acct.kind,
          });
        } catch (mailErr) {
          console.error(
            `[importPersonsCsv] Failed to send welcome email to ${acct.email}:`,
            mailErr instanceof Error ? mailErr.message : mailErr,
          );
        }
      }
    }
  }

  return {
    dryRun,
    totalRows: dataRows.length,
    validRows: preview.length,
    errorCount: errors.length,
    createdCount,
    skippedCount,
    errors,
    preview,
  };
}

export const roleGrantSchema = z
  .object({
    role: z.enum(['admin', 'moderator', 'advisor']),
  })
  .strict();

export const roleParamSchema = z.enum(['admin', 'moderator', 'advisor']);

export async function grantPersonRole(
  pool: pg.Pool,
  actorPersonId: string,
  personId: string,
  role: PersonRole,
): Promise<AdminPerson> {
  const validId = uuidSchema.parse(personId);

  await withTransaction(async (client) => {
    if (role === 'admin' || role === 'advisor') {
      const stateRes = await client.query<{ primary_admin_person_id: string | null }>(
        `SELECT primary_admin_person_id FROM society_state WHERE id = 1 FOR UPDATE`,
      );
      const primaryAdminId = stateRes.rows[0]?.primary_admin_person_id ?? null;
      if (primaryAdminId !== null && primaryAdminId !== actorPersonId) {
        throw new ForbiddenError(
          'primary_admin_required',
          'Primary admin authority was already transferred.',
        );
      }
    }

    const personRes = await client.query<{ id: string; kind: PersonKind }>(
      `SELECT id, kind FROM persons WHERE id = $1 FOR UPDATE`,
      [validId],
    );
    const person = personRes.rows[0];
    if (!person) {
      throw new NotFoundError('person_not_found', 'Person not found.');
    }

    if (role === 'advisor' && person.kind !== 'faculty') {
      throw new UnprocessableError(
        'advisor_must_be_faculty',
        'Only faculty persons can hold the advisor role.',
      );
    }

    await client.query(
      `INSERT INTO person_roles (person_id, role, granted_by_person_id)
       VALUES ($1, $2, $3)
       ON CONFLICT (person_id, role) DO NOTHING`,
      [validId, role, actorPersonId],
    );

    await recordAuditLog(client, {
      actorPersonId,
      action: 'person.role.grant',
      targetType: 'person',
      targetId: validId,
      metadata: { role },
    });
  }, pool);

  return getAdminPersonById(pool, validId);
}

export async function revokePersonRole(
  pool: pg.Pool,
  actorPersonId: string,
  personId: string,
  role: PersonRole,
): Promise<AdminPerson> {
  const validId = uuidSchema.parse(personId);

  await withTransaction(async (client) => {
    let primaryAdminId: string | null = null;
    if (role === 'admin' || role === 'advisor') {
      const stateRes = await client.query<{ primary_admin_person_id: string | null }>(
        `SELECT primary_admin_person_id FROM society_state WHERE id = 1 FOR UPDATE`,
      );
      primaryAdminId = stateRes.rows[0]?.primary_admin_person_id ?? null;
      if (primaryAdminId !== null && primaryAdminId !== actorPersonId) {
        throw new ForbiddenError(
          'primary_admin_required',
          'Primary admin authority was already transferred.',
        );
      }
    }

    const personRes = await client.query<{ id: string }>(
      `SELECT id FROM persons WHERE id = $1 FOR UPDATE`,
      [validId],
    );
    if (!personRes.rows[0]) {
      throw new NotFoundError('person_not_found', 'Person not found.');
    }

    if (role === 'admin') {
      if (primaryAdminId === validId) {
        throw new ConflictError(
          'cannot_remove_primary_admin',
          'Cannot revoke admin role from the Primary Admin (General Secretary). Transfer GS authority first.',
        );
      }

      const remainingAdminsRes = await client.query<{ cnt: number }>(
        `SELECT COUNT(*)::int AS cnt
         FROM person_roles
         WHERE role = 'admin' AND person_id <> $1`,
        [validId],
      );
      if ((remainingAdminsRes.rows[0]?.cnt ?? 0) < 1) {
        throw new ConflictError(
          'cannot_leave_zero_admins',
          'Cannot revoke the last remaining admin role.',
        );
      }
    }

    await client.query(
      `DELETE FROM person_roles WHERE person_id = $1 AND role = $2`,
      [validId, role],
    );

    await recordAuditLog(client, {
      actorPersonId,
      action: 'person.role.revoke',
      targetType: 'person',
      targetId: validId,
      metadata: { role },
    });
  }, pool);

  return getAdminPersonById(pool, validId);
}
