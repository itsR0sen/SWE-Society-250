import type pg from 'pg';
import { z } from 'zod';
import { withTransaction } from '../db/pool.js';
import {
  ConflictError,
  ForbiddenError,
  NotFoundError,
  UnprocessableError,
} from '../lib/errors.js';
import type { PersonKind, UserStatus } from '../lib/identity.js';
import { nfcTrimmedString, uuidSchema } from '../lib/validation.js';
import { recordAuditLog, type DbQueryable } from './audit.service.js';

export interface CommitteePosition {
  id: string;
  slug: string;
  title: string;
  groupName: 'Leadership' | 'Secretaries';
  isGs: boolean;
  allowMultiple: boolean;
  sortOrder: number;
  defaultResponsibilities: string[];
}

export interface CommitteeTerm {
  id: string;
  name: string;
  session: string;
  status: 'draft' | 'active' | 'archived';
  startsAt: string | null;
  endsAt: string | null;
  activatedAt: string | null;
  archivedAt: string | null;
  createdAt: string;
}

export interface CommitteeMember {
  id: string;
  termId: string;
  personId: string;
  positionId: string;
  positionSlug: string;
  positionTitle: string;
  groupName: 'Leadership' | 'Secretaries';
  isGs: boolean;
  roleTitleOverride: string | null;
  responsibilities: string[];
  sortOrder: number;
  personName: string;
  personKind: PersonKind;
  personSession: string | null;
  personPhotoUrl: string;
}

export interface CommitteeTermWithMembers extends CommitteeTerm {
  members: CommitteeMember[];
}

export interface ActivateCommitteeTermResult {
  term: CommitteeTerm;
  transferId: string;
  primaryAdminPersonId: string;
  outgoingPersonId: string | null;
  keepOutgoingAsAdmin: boolean;
}

interface PositionDbRow {
  id: string;
  slug: string;
  title: string;
  group_name: 'Leadership' | 'Secretaries';
  is_gs: boolean;
  allow_multiple: boolean;
  sort_order: number;
  default_responsibilities: string[] | null;
}

interface TermDbRow {
  id: string;
  name: string;
  session: string;
  status: 'draft' | 'active' | 'archived';
  starts_at: string | null;
  ends_at: string | null;
  activated_at: Date | string | null;
  archived_at: Date | string | null;
  created_at: Date | string;
}

interface MemberDbRow {
  id: string;
  term_id: string;
  person_id: string;
  position_id: string;
  position_slug: string;
  position_title: string;
  group_name: 'Leadership' | 'Secretaries';
  is_gs: boolean;
  role_title_override: string | null;
  responsibilities: string[] | null;
  sort_order: number;
  person_name: string;
  person_kind: PersonKind;
  person_session: string | null;
  person_photo_url: string;
}

function toIsoNullable(val: Date | string | null): string | null {
  if (val === null) return null;
  return val instanceof Date ? val.toISOString() : new Date(val).toISOString();
}

function mapPosition(row: PositionDbRow): CommitteePosition {
  return {
    id: row.id,
    slug: row.slug,
    title: row.title,
    groupName: row.group_name,
    isGs: row.is_gs,
    allowMultiple: row.allow_multiple,
    sortOrder: row.sort_order,
    defaultResponsibilities: row.default_responsibilities ?? [],
  };
}

function mapTerm(row: TermDbRow): CommitteeTerm {
  return {
    id: row.id,
    name: row.name,
    session: row.session,
    status: row.status,
    startsAt: row.starts_at,
    endsAt: row.ends_at,
    activatedAt: toIsoNullable(row.activated_at),
    archivedAt: toIsoNullable(row.archived_at),
    createdAt:
      row.created_at instanceof Date
        ? row.created_at.toISOString()
        : new Date(row.created_at).toISOString(),
  };
}

function mapMember(row: MemberDbRow): CommitteeMember {
  return {
    id: row.id,
    termId: row.term_id,
    personId: row.person_id,
    positionId: row.position_id,
    positionSlug: row.position_slug,
    positionTitle: row.position_title,
    groupName: row.group_name,
    isGs: row.is_gs,
    roleTitleOverride: row.role_title_override,
    responsibilities: row.responsibilities ?? [],
    sortOrder: row.sort_order,
    personName: row.person_name,
    personKind: row.person_kind,
    personSession: row.person_session,
    personPhotoUrl: row.person_photo_url,
  };
}

const TERM_SELECT_COLS = `
  id,
  name,
  session,
  status,
  TO_CHAR(starts_at, 'YYYY-MM-DD') AS starts_at,
  TO_CHAR(ends_at, 'YYYY-MM-DD') AS ends_at,
  activated_at,
  archived_at,
  created_at
`;

async function loadTermMembers(db: DbQueryable, termId: string): Promise<CommitteeMember[]> {
  const res = await db.query<MemberDbRow>(
    `SELECT
       cm.id,
       cm.term_id,
       cm.person_id,
       cm.position_id,
       cp.slug AS position_slug,
       cp.title AS position_title,
       cp.group_name,
       cp.is_gs,
       cm.role_title_override,
       cm.responsibilities,
       cm.sort_order,
       p.full_name AS person_name,
       p.kind AS person_kind,
       p.session AS person_session,
       p.photo_url AS person_photo_url
     FROM committee_members cm
     JOIN committee_positions cp ON cp.id = cm.position_id
     JOIN persons p ON p.id = cm.person_id
     WHERE cm.term_id = $1
     ORDER BY cm.sort_order ASC, cp.sort_order ASC, p.full_name ASC, cm.id ASC`,
    [termId],
  );
  return res.rows.map(mapMember);
}

export async function listCommitteePositions(db: DbQueryable): Promise<CommitteePosition[]> {
  const res = await db.query<PositionDbRow>(
    `SELECT id, slug, title, group_name, is_gs, allow_multiple, sort_order, default_responsibilities
     FROM committee_positions
     ORDER BY sort_order ASC, slug ASC`,
  );
  return res.rows.map(mapPosition);
}

export async function getActiveCommittee(
  db: DbQueryable,
): Promise<CommitteeTermWithMembers | null> {
  const res = await db.query<TermDbRow>(
    `SELECT ${TERM_SELECT_COLS}
     FROM committee_terms
     WHERE status = 'active'
     LIMIT 1`,
  );
  const row = res.rows[0];
  if (!row) {
    return null;
  }
  const members = await loadTermMembers(db, row.id);
  return {
    ...mapTerm(row),
    members,
  };
}

export async function listCommitteeTerms(db: DbQueryable): Promise<CommitteeTerm[]> {
  const res = await db.query<TermDbRow>(
    `SELECT ${TERM_SELECT_COLS}
     FROM committee_terms
     ORDER BY
       CASE status WHEN 'active' THEN 0 WHEN 'draft' THEN 1 ELSE 2 END,
       COALESCE(starts_at, created_at::date) DESC,
       created_at DESC`,
  );
  return res.rows.map(mapTerm);
}

export async function getCommitteeTermById(
  db: DbQueryable,
  termId: string,
): Promise<CommitteeTermWithMembers> {
  const validId = uuidSchema.parse(termId);
  const res = await db.query<TermDbRow>(
    `SELECT ${TERM_SELECT_COLS}
     FROM committee_terms
     WHERE id = $1`,
    [validId],
  );
  const row = res.rows[0];
  if (!row) {
    throw new NotFoundError('term_not_found', 'Committee term not found.');
  }
  const members = await loadTermMembers(db, row.id);
  return {
    ...mapTerm(row),
    members,
  };
}

const isoDateSchema = z
  .string()
  .trim()
  .regex(/^\d{4}-\d{2}-\d{2}$/, 'Date must be in YYYY-MM-DD format.')
  .refine((val) => {
    const parsed = new Date(`${val}T00:00:00.000Z`);
    return !Number.isNaN(parsed.getTime()) && parsed.toISOString().slice(0, 10) === val;
  }, 'Invalid calendar date.');

const createTermSchema = z
  .object({
    name: nfcTrimmedString(2, 100),
    session: nfcTrimmedString(4, 20),
    status: z.enum(['draft', 'active', 'archived']),
    startsAt: isoDateSchema.nullable().optional(),
    endsAt: isoDateSchema.nullable().optional(),
  })
  .strict();

const updateTermSchema = z
  .object({
    name: nfcTrimmedString(2, 100).optional(),
    session: nfcTrimmedString(4, 20).optional(),
    startsAt: isoDateSchema.nullable().optional(),
    endsAt: isoDateSchema.nullable().optional(),
  })
  .strict();

export async function createCommitteeTerm(
  pool: pg.Pool,
  actorPersonId: string,
  rawBody: unknown,
): Promise<CommitteeTerm> {
  const data = createTermSchema.parse(rawBody);

  if (data.status === 'active') {
    throw new UnprocessableError(
      'invalid_term_status',
      'Committee terms can only be created with status "draft" or "archived". Use activate for handover.',
    );
  }

  if (data.startsAt && data.endsAt && data.endsAt < data.startsAt) {
    throw new UnprocessableError(
      'invalid_date_range',
      'endsAt must be on or after startsAt.',
    );
  }

  return withTransaction(async (client) => {
    const res = await client.query<TermDbRow>(
      `INSERT INTO committee_terms (
         name, session, status, starts_at, ends_at, archived_at, created_by_person_id
       ) VALUES (
         $1, $2, $3, $4::date, $5::date,
         CASE WHEN $3 = 'archived' THEN NOW() ELSE NULL END,
         $6
       )
       RETURNING ${TERM_SELECT_COLS}`,
      [
        data.name,
        data.session,
        data.status,
        data.startsAt ?? null,
        data.endsAt ?? null,
        actorPersonId,
      ],
    );
    const created = res.rows[0];
    if (!created) {
      throw new Error('Failed to create committee term.');
    }

    await recordAuditLog(client, {
      actorPersonId,
      action: 'committee.term.create',
      targetType: 'committee_term',
      targetId: created.id,
      metadata: { name: data.name, session: data.session, status: data.status },
    });

    return mapTerm(created);
  }, pool);
}

export async function updateCommitteeTerm(
  pool: pg.Pool,
  actorPersonId: string,
  termId: string,
  rawBody: unknown,
): Promise<CommitteeTerm> {
  const validId = uuidSchema.parse(termId);
  const data = updateTermSchema.parse(rawBody);

  return withTransaction(async (client) => {
    const existingRes = await client.query<TermDbRow>(
      `SELECT ${TERM_SELECT_COLS}
       FROM committee_terms
       WHERE id = $1
       FOR UPDATE`,
      [validId],
    );
    const existing = existingRes.rows[0];
    if (!existing) {
      throw new NotFoundError('term_not_found', 'Committee term not found.');
    }

    const nextStartsAt = data.startsAt !== undefined ? data.startsAt : existing.starts_at;
    const nextEndsAt = data.endsAt !== undefined ? data.endsAt : existing.ends_at;
    if (nextStartsAt && nextEndsAt && nextEndsAt < nextStartsAt) {
      throw new UnprocessableError(
        'invalid_date_range',
        'endsAt must be on or after startsAt.',
      );
    }

    const updatedRes = await client.query<TermDbRow>(
      `UPDATE committee_terms
       SET name = $1,
           session = $2,
           starts_at = $3::date,
           ends_at = $4::date
       WHERE id = $5
       RETURNING ${TERM_SELECT_COLS}`,
      [
        data.name ?? existing.name,
        data.session ?? existing.session,
        nextStartsAt,
        nextEndsAt,
        validId,
      ],
    );
    const updated = updatedRes.rows[0];
    if (!updated) {
      throw new Error('Failed to update committee term.');
    }

    await recordAuditLog(client, {
      actorPersonId,
      action: 'committee.term.update',
      targetType: 'committee_term',
      targetId: validId,
      metadata: { updatedFields: Object.keys(data) },
    });

    return mapTerm(updated);
  }, pool);
}

const putMembersSchema = z
  .object({
    members: z.array(
      z
        .object({
          personId: z.string().uuid(),
          positionId: z.string().uuid(),
          roleTitleOverride: nfcTrimmedString(1, 100).nullable().optional(),
          responsibilities: z.array(nfcTrimmedString(1, 300)).optional(),
          sortOrder: z.number().int().min(1).max(999).optional(),
        })
        .strict(),
    ),
  })
  .strict();

export async function replaceCommitteeMembers(
  pool: pg.Pool,
  actorPersonId: string,
  termId: string,
  rawBody: unknown,
): Promise<CommitteeTermWithMembers> {
  const validId = uuidSchema.parse(termId);
  const { members } = putMembersSchema.parse(rawBody);

  await withTransaction(async (client) => {
    const termRes = await client.query<{ id: string; status: 'draft' | 'active' | 'archived' }>(
      `SELECT id, status FROM committee_terms WHERE id = $1 FOR UPDATE`,
      [validId],
    );
    const term = termRes.rows[0];
    if (!term) {
      throw new NotFoundError('term_not_found', 'Committee term not found.');
    }

    const seenPersons = new Set<string>();
    for (const m of members) {
      if (seenPersons.has(m.personId)) {
        throw new UnprocessableError(
          'duplicate_member',
          'A person cannot hold multiple positions in the same committee term.',
        );
      }
      seenPersons.add(m.personId);
    }

    // Load positions map
    const posRes = await client.query<PositionDbRow>(
      `SELECT id, slug, title, group_name, is_gs, allow_multiple, sort_order, default_responsibilities
       FROM committee_positions`,
    );
    const posById = new Map(posRes.rows.map((p) => [p.id, p]));

    const singleHolderCounts = new Map<string, number>();
    let incomingGsPersonId: string | null = null;

    for (const m of members) {
      const pos = posById.get(m.positionId);
      if (!pos) {
        throw new UnprocessableError(
          'invalid_position',
          `Unknown committee position "${m.positionId}".`,
        );
      }
      if (!pos.allow_multiple) {
        const count = (singleHolderCounts.get(pos.id) ?? 0) + 1;
        if (count > 1) {
          throw new ConflictError(
            'position_already_filled',
            `Position "${pos.title}" allows only one holder per term.`,
          );
        }
        singleHolderCounts.set(pos.id, count);
      }
      if (pos.is_gs) {
        incomingGsPersonId = m.personId;
      }
    }

    // Verify all persons exist & enforce position eligibility + Executive Member caps
    if (members.length > 0) {
      const personIds = members.map((m) => m.personId);
      const personsRes = await client.query<{
        id: string;
        kind: 'student' | 'faculty' | 'alumni';
        full_name: string;
        session: string | null;
      }>(
        `SELECT id, kind, full_name, session FROM persons WHERE id = ANY($1::uuid[])`,
        [personIds],
      );
      if (personsRes.rows.length !== personIds.length) {
        throw new UnprocessableError(
          'person_not_found',
          'One or more specified persons do not exist.',
        );
      }

      const facultyOnlySlugs = new Set(['president', 'treasurer']);
      const personById = new Map(personsRes.rows.map((r) => [r.id, r]));
      let execMemberCount = 0;
      const execBatchCounts = new Map<string, number>();

      for (const m of members) {
        const pos = posById.get(m.positionId)!;
        const person = personById.get(m.personId)!;
        if (facultyOnlySlugs.has(pos.slug) && person.kind !== 'faculty') {
          throw new UnprocessableError(
            'faculty_only_position',
            `Position "${pos.title}" is only for faculty members ("${person.full_name}" is a ${person.kind}).`,
          );
        }
        if (pos.slug === 'exec_member') {
          if (person.kind !== 'student' || !person.session) {
            throw new UnprocessableError(
              'student_only_position',
              `Executive Member position is for currently running student batches only ("${person.full_name}" is not a student with a batch).`,
            );
          }
          execMemberCount += 1;
          if (execMemberCount > 8) {
            throw new ConflictError(
              'exec_member_limit_exceeded',
              'A committee term can have at most 8 Executive Members (2 from each running batch).',
            );
          }
          const batchCount = (execBatchCounts.get(person.session) ?? 0) + 1;
          if (batchCount > 2) {
            throw new ConflictError(
              'exec_member_batch_limit_exceeded',
              `Batch ${person.session} already has 2 Executive Members (maximum 2 per batch).`,
            );
          }
          execBatchCounts.set(person.session, batchCount);
        }
      }
    }

    // Active term GS protection
    if (term.status === 'active') {
      const currentGsRes = await client.query<{ person_id: string }>(
        `SELECT cm.person_id
         FROM committee_members cm
         JOIN committee_positions cp ON cp.id = cm.position_id
         WHERE cm.term_id = $1 AND cp.is_gs = TRUE`,
        [validId],
      );
      const currentGs = currentGsRes.rows[0]?.person_id ?? null;
      if (currentGs !== null && incomingGsPersonId !== currentGs) {
        throw new ConflictError(
          'cannot_replace_active_gs_without_handover',
          'Cannot remove or replace the General Secretary on an active committee term without a handover.',
        );
      }
    }

    await client.query(`DELETE FROM committee_members WHERE term_id = $1`, [validId]);

    for (const m of members) {
      const pos = posById.get(m.positionId)!;
      const responsibilities = m.responsibilities ?? pos.default_responsibilities ?? [];
      const sortOrder = m.sortOrder ?? pos.sort_order;
      await client.query(
        `INSERT INTO committee_members (
           term_id, person_id, position_id, role_title_override, responsibilities, sort_order
         ) VALUES ($1, $2, $3, $4, $5, $6)`,
        [
          validId,
          m.personId,
          m.positionId,
          m.roleTitleOverride ?? null,
          responsibilities,
          sortOrder,
        ],
      );
    }

    await recordAuditLog(client, {
      actorPersonId,
      action: 'committee.members.replace',
      targetType: 'committee_term',
      targetId: validId,
      metadata: { memberCount: members.length },
    });
  }, pool);

  return getCommitteeTermById(pool, validId);
}

const activateTermSchema = z
  .object({
    gsPersonId: z.string().uuid(),
    keepOutgoingAsAdmin: z.boolean().default(false),
  })
  .strict();

export async function activateCommitteeTerm(
  pool: pg.Pool,
  actorPersonId: string,
  termId: string,
  rawBody: unknown,
): Promise<ActivateCommitteeTermResult> {
  const validTermId = uuidSchema.parse(termId);
  const { gsPersonId, keepOutgoingAsAdmin } = activateTermSchema.parse(rawBody);

  return withTransaction(async (client) => {
    // Step 1: Lock society_state singleton
    const stateRes = await client.query<{
      primary_admin_person_id: string | null;
      active_committee_term_id: string | null;
    }>(
      `SELECT primary_admin_person_id, active_committee_term_id
       FROM society_state
       WHERE id = 1
       FOR UPDATE`,
    );
    const state = stateRes.rows[0];
    if (!state) {
      throw new Error('society_state singleton row (id = 1) is missing.');
    }
    if (state.primary_admin_person_id !== null && state.primary_admin_person_id !== actorPersonId) {
      throw new ForbiddenError(
        'primary_admin_required',
        'Primary admin authority was already transferred.',
      );
    }
    const fromPersonId = state.primary_admin_person_id;
    const fromTermId = state.active_committee_term_id;

    // Step 2: Verify target term exists and is draft
    const termRes = await client.query<TermDbRow>(
      `SELECT ${TERM_SELECT_COLS}
       FROM committee_terms
       WHERE id = $1
       FOR UPDATE`,
      [validTermId],
    );
    const term = termRes.rows[0];
    if (!term) {
      throw new NotFoundError('term_not_found', 'Committee term not found.');
    }
    if (term.status !== 'draft') {
      throw new ConflictError(
        'term_not_draft',
        'Only draft committee terms can be activated.',
      );
    }

    // Step 3: Verify gsPersonId holds is_gs = TRUE in this term
    const gsMemberRes = await client.query<{ person_id: string }>(
      `SELECT cm.person_id
       FROM committee_members cm
       JOIN committee_positions cp ON cp.id = cm.position_id
       WHERE cm.term_id = $1 AND cp.is_gs = TRUE`,
      [validTermId],
    );
    const gsMember = gsMemberRes.rows[0];
    if (!gsMember || gsMember.person_id !== gsPersonId) {
      throw new UnprocessableError(
        'gs_position_mismatch',
        'Specified gsPersonId is not assigned to the General Secretary position in this draft term.',
      );
    }

    // Step 4: Verify gsPersonId has a verified, active user account
    const gsUserRes = await client.query<{
      id: string;
      email_verified: boolean;
      status: UserStatus;
    }>(
      `SELECT id, email_verified, status
       FROM users
       WHERE person_id = $1
       FOR UPDATE`,
      [gsPersonId],
    );
    const gsUser = gsUserRes.rows[0];
    if (!gsUser || !gsUser.email_verified || gsUser.status !== 'active') {
      throw new UnprocessableError(
        'gs_needs_account',
        'Incoming General Secretary must have a verified, active account before activation.',
      );
    }

    // Step 5: Archive prior active term if present
    if (fromTermId !== null) {
      await client.query(
        `UPDATE committee_terms
         SET status = 'archived',
             archived_at = NOW()
         WHERE id = $1`,
        [fromTermId],
      );
    }

    // Step 6: Activate target term
    const activatedTermRes = await client.query<TermDbRow>(
      `UPDATE committee_terms
       SET status = 'active',
           activated_at = NOW()
       WHERE id = $1
       RETURNING ${TERM_SELECT_COLS}`,
      [validTermId],
    );
    const activatedTermRow = activatedTermRes.rows[0];
    if (!activatedTermRow) {
      throw new Error('Failed to activate committee term.');
    }

    // Step 7: Grant admin role to incoming GS
    await client.query(
      `INSERT INTO person_roles (person_id, role, granted_by_person_id)
       VALUES ($1, 'admin', $2)
       ON CONFLICT (person_id, role) DO NOTHING`,
      [gsPersonId, actorPersonId],
    );

    // Step 8: Self-handover guard & outgoing admin revocation
    if (fromPersonId !== null && fromPersonId !== gsPersonId && !keepOutgoingAsAdmin) {
      await client.query(
        `DELETE FROM person_roles
         WHERE person_id = $1 AND role = 'admin'`,
        [fromPersonId],
      );
    }

    // Revoke outgoing GS active sessions so they are automatically logged out
    if (fromPersonId !== null && fromPersonId !== gsPersonId) {
      await client.query(
        `UPDATE users
         SET token_version = token_version + 1,
             updated_at = NOW()
         WHERE person_id = $1`,
        [fromPersonId],
      );
      await client.query(
        `UPDATE refresh_tokens
         SET revoked_at = NOW()
         WHERE user_id = (SELECT id FROM users WHERE person_id = $1)
           AND revoked_at IS NULL`,
        [fromPersonId],
      );
    }

    const adminCountRes = await client.query<{ cnt: number }>(
      `SELECT COUNT(*)::int AS cnt FROM person_roles WHERE role = 'admin'`,
    );
    if ((adminCountRes.rows[0]?.cnt ?? 0) < 1) {
      throw new ConflictError(
        'cannot_leave_zero_admins',
        'Handover aborted because zero admins would remain.',
      );
    }

    // Step 9: Update society_state
    await client.query(
      `UPDATE society_state
       SET primary_admin_person_id = $1,
           active_committee_term_id = $2,
           updated_at = NOW()
       WHERE id = 1`,
      [gsPersonId, validTermId],
    );

    // Step 10: Insert authority_transfers, audit_log, and notifications
    const transferRes = await client.query<{ id: string }>(
      `INSERT INTO authority_transfers (
         from_person_id, to_person_id, from_term_id, to_term_id,
         keep_outgoing_as_admin, transferred_by_person_id
       ) VALUES ($1, $2, $3, $4, $5, $6)
       RETURNING id`,
      [
        fromPersonId,
        gsPersonId,
        fromTermId,
        validTermId,
        keepOutgoingAsAdmin,
        actorPersonId,
      ],
    );
    const transferId = transferRes.rows[0]?.id;
    if (!transferId) {
      throw new Error('Failed to insert authority transfer record.');
    }

    await recordAuditLog(client, {
      actorPersonId,
      action: 'gs.handover',
      targetType: 'committee_term',
      targetId: validTermId,
      metadata: {
        transferId,
        fromPersonId,
        toPersonId: gsPersonId,
        fromTermId,
        toTermId: validTermId,
        keepOutgoingAsAdmin,
      },
    });

    await client.query(
      `INSERT INTO notifications (recipient_person_id, type, title, body, entity_type, entity_id)
       VALUES ($1, 'gs_handover', 'Primary Admin (GS) Authority Assigned', $2, 'committee_term', $3)`,
      [
        gsPersonId,
        `You are now the General Secretary & Primary Admin for ${activatedTermRow.name}.`,
        validTermId,
      ],
    );

    if (fromPersonId !== null && fromPersonId !== gsPersonId) {
      await client.query(
        `INSERT INTO notifications (recipient_person_id, type, title, body, entity_type, entity_id)
         VALUES ($1, 'gs_handover', 'GS Handover Completed', $2, 'committee_term', $3)`,
        [
          fromPersonId,
          `Primary Admin (GS) authority has been transferred for ${activatedTermRow.name}.`,
          validTermId,
        ],
      );
    }

    // Step 11: Bump token_version and revoke refresh_tokens for both users
    const affectedPersonIds =
      fromPersonId !== null && fromPersonId !== gsPersonId
        ? [gsPersonId, fromPersonId]
        : [gsPersonId];

    const updatedUsersRes = await client.query<{ id: string }>(
      `UPDATE users
       SET token_version = token_version + 1
       WHERE person_id = ANY($1::uuid[])
       RETURNING id`,
      [affectedPersonIds],
    );

    const affectedUserIds = updatedUsersRes.rows.map((r) => r.id);
    if (affectedUserIds.length > 0) {
      await client.query(
        `UPDATE refresh_tokens
         SET revoked_at = COALESCE(revoked_at, NOW())
         WHERE user_id = ANY($1::uuid[]) AND revoked_at IS NULL`,
        [affectedUserIds],
      );
    }

    return {
      term: mapTerm(activatedTermRow),
      transferId,
      primaryAdminPersonId: gsPersonId,
      outgoingPersonId: fromPersonId,
      keepOutgoingAsAdmin,
    };
  }, pool);
}
