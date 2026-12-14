import type pg from 'pg';
import { withTransaction } from '../db/pool.js';
import {
  ConflictError,
  ForbiddenError,
  NotFoundError,
  UnprocessableError,
} from '../lib/errors.js';
import type { PersonKind, PersonRole } from '../lib/identity.js';
import type { DbQueryable } from './audit.service.js';
import { createNotification } from './notifications.service.js';

export type ConnectionStatus = 'pending' | 'accepted';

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

export interface ConnectionRecord {
  pairId: string;
  fromPersonId: string;
  toPersonId: string;
  otherPerson: PersonSummary;
  status: ConnectionStatus;
  createdAt: string;
  updatedAt: string;
}

interface ConnectionJoinedRow {
  pair_id: string;
  from_person_id: string;
  to_person_id: string;
  status: ConnectionStatus;
  created_at: Date | string;
  updated_at: Date | string;
  other_id: string;
  other_full_name: string;
  other_kind: PersonKind;
  other_reg_no: string | null;
  other_session: string | null;
  other_dept_code: string | null;
  other_designation: string;
  other_company: string;
  other_job_role: string;
  other_location: string;
  other_domain: string;
  other_open_to_mentor: boolean;
  other_bio: string;
  other_skills: string[];
  other_photo_url: string;
  other_is_committee_member: boolean;
  other_has_active_membership: boolean;
  other_member_code: string | null;
  other_roles: PersonRole[] | null;
}

function toIso(val: Date | string): string {
  return val instanceof Date ? val.toISOString() : new Date(val).toISOString();
}

export function buildPairId(personA: string, personB: string): string {
  return personA < personB ? `${personA}_${personB}` : `${personB}_${personA}`;
}

function mapConnectionRow(row: ConnectionJoinedRow): ConnectionRecord {
  const isCommitteeMember = Boolean(row.other_is_committee_member);
  const isPaidMember = Boolean(row.other_has_active_membership) || isCommitteeMember;
  return {
    pairId: row.pair_id,
    fromPersonId: row.from_person_id,
    toPersonId: row.to_person_id,
    otherPerson: {
      id: row.other_id,
      fullName: row.other_full_name,
      kind: row.other_kind,
      regNo: row.other_reg_no,
      session: row.other_session,
      deptCode: row.other_dept_code,
      designation: row.other_designation,
      company: row.other_company,
      jobRole: row.other_job_role,
      location: row.other_location,
      domain: row.other_domain,
      openToMentor: Boolean(row.other_open_to_mentor),
      bio: row.other_bio,
      skills: row.other_skills ?? [],
      photoUrl: row.other_photo_url,
      isCommitteeMember,
      isPaidMember,
      memberCode: row.other_member_code,
      roles: (row.other_roles ?? []) as PersonRole[],
    },
    status: row.status,
    createdAt: toIso(row.created_at),
    updatedAt: toIso(row.updated_at),
  };
}

const CONNECTION_SELECT = `
  SELECT
    c.pair_id,
    c.from_person_id,
    c.to_person_id,
    c.status,
    c.created_at,
    c.updated_at,
    p.id AS other_id,
    p.full_name AS other_full_name,
    p.kind AS other_kind,
    p.reg_no AS other_reg_no,
    p.session AS other_session,
    p.dept_code AS other_dept_code,
    p.designation AS other_designation,
    p.company AS other_company,
    p.job_role AS other_job_role,
    p.location AS other_location,
    p.domain AS other_domain,
    p.open_to_mentor AS other_open_to_mentor,
    p.bio AS other_bio,
    p.skills AS other_skills,
    p.photo_url AS other_photo_url,
    EXISTS (
      SELECT 1
      FROM committee_members cm
      JOIN committee_terms ct ON ct.id = cm.term_id
      WHERE cm.person_id = p.id AND ct.status = 'active'
    ) AS other_is_committee_member,
    (m.status = 'active' AND (m.paid_until IS NULL OR m.paid_until >= CURRENT_DATE)) AS other_has_active_membership,
    m.member_code AS other_member_code,
    COALESCE(
      (SELECT array_agg(pr.role ORDER BY pr.role)
       FROM person_roles pr
       WHERE pr.person_id = p.id),
      '{}'::text[]
    ) AS other_roles
  FROM connections c
  JOIN persons p ON p.id = CASE
    WHEN c.from_person_id = $1 THEN c.to_person_id
    ELSE c.from_person_id
  END
  LEFT JOIN memberships m ON m.person_id = p.id
`;

async function loadConnectionByPairId(
  db: DbQueryable,
  viewerPersonId: string,
  pairId: string,
): Promise<ConnectionRecord> {
  const res = await db.query<ConnectionJoinedRow>(
    `${CONNECTION_SELECT}
     WHERE c.pair_id = $2 AND (c.from_person_id = $1 OR c.to_person_id = $1)`,
    [viewerPersonId, pairId],
  );
  const row = res.rows[0];
  if (!row) {
    throw new NotFoundError('connection_not_found', 'Connection not found.');
  }
  return mapConnectionRow(row);
}

export async function listConnections(
  db: pg.Pool,
  viewerPersonId: string,
  status?: ConnectionStatus,
): Promise<ConnectionRecord[]> {
  const params: unknown[] = [viewerPersonId];
  let statusClause = '';
  if (status) {
    params.push(status);
    statusClause = `AND c.status = $2`;
  }

  const res = await db.query<ConnectionJoinedRow>(
    `${CONNECTION_SELECT}
     WHERE (c.from_person_id = $1 OR c.to_person_id = $1)
     ${statusClause}
     ORDER BY c.updated_at DESC, c.pair_id ASC`,
    params,
  );
  return res.rows.map(mapConnectionRow);
}

export async function createConnectionRequest(
  pool: pg.Pool,
  fromPersonId: string,
  toPersonId: string,
): Promise<ConnectionRecord> {
  if (fromPersonId === toPersonId) {
    throw new UnprocessableError('cannot_connect_self', 'You cannot send a connection request to yourself.');
  }

  return withTransaction(async (client) => {
    const targetRes = await client.query<{ id: string; full_name: string }>(
      `SELECT id, full_name FROM persons WHERE id = $1`,
      [toPersonId],
    );
    if (!targetRes.rows[0]) {
      throw new NotFoundError('person_not_found', 'Target person not found.');
    }

    const fromRes = await client.query<{ full_name: string }>(
      `SELECT full_name FROM persons WHERE id = $1`,
      [fromPersonId],
    );
    const fromName = fromRes.rows[0]?.full_name ?? 'A community member';

    const pairId = buildPairId(fromPersonId, toPersonId);
    const existing = await client.query<{ pair_id: string }>(
      `SELECT pair_id FROM connections WHERE pair_id = $1`,
      [pairId],
    );
    if (existing.rows[0]) {
      throw new ConflictError('connection_exists', 'A connection or pending request already exists.');
    }

    await client.query(
      `INSERT INTO connections (pair_id, from_person_id, to_person_id, status)
       VALUES ($1, $2, $3, 'pending')`,
      [pairId, fromPersonId, toPersonId],
    );

    await createNotification(client, {
      recipientPersonId: toPersonId,
      type: 'connection_request',
      title: 'New connection request',
      body: `${fromName} sent you a connection request.`,
      entityType: 'person',
      entityId: fromPersonId,
    });

    return loadConnectionByPairId(client, fromPersonId, pairId);
  }, pool);
}

export async function acceptConnectionRequest(
  pool: pg.Pool,
  actorPersonId: string,
  pairId: string,
): Promise<ConnectionRecord> {
  return withTransaction(async (client) => {
    const res = await client.query<{
      pair_id: string;
      from_person_id: string;
      to_person_id: string;
      status: ConnectionStatus;
    }>(
      `SELECT pair_id, from_person_id, to_person_id, status
       FROM connections
       WHERE pair_id = $1
       FOR UPDATE`,
      [pairId],
    );

    const row = res.rows[0];
    if (!row) {
      throw new NotFoundError('connection_not_found', 'Connection request not found.');
    }

    if (row.to_person_id !== actorPersonId) {
      throw new ForbiddenError('forbidden', 'Only the recipient can accept a connection request.');
    }

    if (row.status === 'pending') {
      await client.query(
        `UPDATE connections SET status = 'accepted' WHERE pair_id = $1`,
        [pairId],
      );

      const acceptorRes = await client.query<{ full_name: string }>(
        `SELECT full_name FROM persons WHERE id = $1`,
        [actorPersonId],
      );
      const acceptorName = acceptorRes.rows[0]?.full_name ?? 'A community member';

      await createNotification(client, {
        recipientPersonId: row.from_person_id,
        type: 'connection_accepted',
        title: 'Connection request accepted',
        body: `${acceptorName} accepted your connection request.`,
        entityType: 'person',
        entityId: actorPersonId,
      });
    }

    return loadConnectionByPairId(client, actorPersonId, pairId);
  }, pool);
}

export async function deleteConnection(
  db: pg.Pool,
  actorPersonId: string,
  pairId: string,
): Promise<void> {
  const res = await db.query<{
    pair_id: string;
    from_person_id: string;
    to_person_id: string;
  }>(
    `SELECT pair_id, from_person_id, to_person_id
     FROM connections
     WHERE pair_id = $1`,
    [pairId],
  );
  const row = res.rows[0];
  if (!row) {
    throw new NotFoundError('connection_not_found', 'Connection not found.');
  }
  if (row.from_person_id !== actorPersonId && row.to_person_id !== actorPersonId) {
    throw new ForbiddenError('forbidden', 'Only connection participants can remove or decline a connection.');
  }

  await db.query(`DELETE FROM connections WHERE pair_id = $1`, [pairId]);
}
