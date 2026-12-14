import type pg from 'pg';
import { z } from 'zod';
import { withTransaction } from '../db/pool.js';
import { BadRequestError, NotFoundError } from '../lib/errors.js';
import {
  buildCursorPage,
  decodeCursor,
  parsePaginationQuery,
  type CursorPage,
} from '../lib/pagination.js';
import { nfcTrimmedString, uuidSchema } from '../lib/validation.js';
import { recordAuditLog, type DbQueryable } from './audit.service.js';
import { getPublicSettings } from './settings.service.js';

export type MembershipStatus = 'active' | 'expired' | 'revoked';
export type PaymentMethod = 'cash' | 'bkash' | 'nagad' | 'bank' | 'other';

export interface MembershipItem {
  id: string;
  personId: string;
  personName: string;
  personRegNo: string | null;
  personSession: string | null;
  memberCode: string;
  status: MembershipStatus;
  paidUntil: string | null;
  createdAt: string;
  updatedAt: string;
}

export interface MembershipPaymentItem {
  id: string;
  membershipId: string;
  personId: string;
  amountBdt: number;
  paymentMethod: PaymentMethod;
  reference: string;
  paidAt: string;
}

export interface MyMembershipResponse {
  isPaidMember: boolean;
  source: 'membership' | 'committee' | 'none';
  membership: MembershipItem | null;
  payments: MembershipPaymentItem[];
}

interface MembershipDbRow {
  id: string;
  person_id: string;
  person_name: string;
  person_reg_no: string | null;
  person_session: string | null;
  member_code: string;
  status: MembershipStatus;
  paid_until: string | null;
  created_at: Date | string;
  updated_at: Date | string;
}

interface PaymentDbRow {
  id: string;
  membership_id: string;
  person_id: string;
  amount_bdt: number;
  payment_method: PaymentMethod;
  reference: string;
  paid_at: Date | string;
}

function toIso(val: Date | string): string {
  return val instanceof Date ? val.toISOString() : new Date(val).toISOString();
}

function mapMembership(row: MembershipDbRow): MembershipItem {
  return {
    id: row.id,
    personId: row.person_id,
    personName: row.person_name,
    personRegNo: row.person_reg_no,
    personSession: row.person_session,
    memberCode: row.member_code,
    status: row.status,
    paidUntil: row.paid_until,
    createdAt: toIso(row.created_at),
    updatedAt: toIso(row.updated_at),
  };
}

function mapPayment(row: PaymentDbRow): MembershipPaymentItem {
  return {
    id: row.id,
    membershipId: row.membership_id,
    personId: row.person_id,
    amountBdt: row.amount_bdt,
    paymentMethod: row.payment_method,
    reference: row.reference,
    paidAt: toIso(row.paid_at),
  };
}

const MEMBERSHIP_SELECT_COLS = `
  m.id,
  m.person_id,
  p.full_name AS person_name,
  p.reg_no AS person_reg_no,
  p.session AS person_session,
  m.member_code,
  m.status,
  TO_CHAR(m.paid_until, 'YYYY-MM-DD') AS paid_until,
  m.created_at,
  m.updated_at
`;

async function getMembershipById(db: DbQueryable, membershipId: string): Promise<MembershipItem> {
  const res = await db.query<MembershipDbRow>(
    `SELECT ${MEMBERSHIP_SELECT_COLS}
     FROM memberships m
     JOIN persons p ON p.id = m.person_id
     WHERE m.id = $1`,
    [membershipId],
  );
  const row = res.rows[0];
  if (!row) {
    throw new NotFoundError('membership_not_found', 'Membership not found.');
  }
  return mapMembership(row);
}

export async function getMyMembership(
  db: DbQueryable,
  personId: string,
  isCommitteeMember: boolean,
): Promise<MyMembershipResponse> {
  const memRes = await db.query<MembershipDbRow & { is_currently_active: boolean }>(
    `SELECT ${MEMBERSHIP_SELECT_COLS},
            (m.status = 'active' AND (m.paid_until IS NULL OR m.paid_until >= CURRENT_DATE)) AS is_currently_active
     FROM memberships m
     JOIN persons p ON p.id = m.person_id
     WHERE m.person_id = $1`,
    [personId],
  );

  const memRow = memRes.rows[0] ?? null;
  const membership = memRow ? mapMembership(memRow) : null;
  const hasActiveMembership = Boolean(memRow?.is_currently_active);

  const paymentsRes = await db.query<PaymentDbRow>(
    `SELECT id, membership_id, person_id, amount_bdt, payment_method, reference, paid_at
     FROM membership_payments
     WHERE person_id = $1
     ORDER BY paid_at DESC, created_at DESC`,
    [personId],
  );

  const source: 'membership' | 'committee' | 'none' = hasActiveMembership
    ? 'membership'
    : isCommitteeMember
      ? 'committee'
      : 'none';

  return {
    isPaidMember: hasActiveMembership || isCommitteeMember,
    source,
    membership,
    payments: paymentsRes.rows.map(mapPayment),
  };
}

const membershipsCursorSchema = z.object({
  createdAt: z.string(),
  id: z.string().uuid(),
});

function escapeLike(raw: string): string {
  return raw.replace(/[\\%_]/g, '\\$&');
}

export async function listMemberships(
  db: DbQueryable,
  query: Record<string, unknown>,
): Promise<CursorPage<MembershipItem>> {
  const { cursor, limit } = parsePaginationQuery(query);
  const q = typeof query.q === 'string' ? query.q.normalize('NFC').trim() : '';
  const statusParam = typeof query.status === 'string' ? query.status.trim() : undefined;

  if (
    statusParam !== undefined &&
    statusParam !== '' &&
    !['active', 'expired', 'revoked'].includes(statusParam)
  ) {
    throw new BadRequestError('validation_error', 'Invalid membership status filter.');
  }

  const conditions: string[] = ['TRUE'];
  const params: unknown[] = [];

  if (q.length > 0) {
    params.push(`%${escapeLike(q)}%`);
    const idx = params.length;
    conditions.push(
      `(p.full_name ILIKE $${idx} OR COALESCE(p.reg_no, '') ILIKE $${idx} OR m.member_code ILIKE $${idx})`,
    );
  }

  if (statusParam && statusParam.length > 0) {
    params.push(statusParam);
    conditions.push(`m.status = $${params.length}`);
  }

  if (cursor) {
    const decoded = decodeCursor(cursor, membershipsCursorSchema);
    params.push(decoded.createdAt, decoded.id);
    conditions.push(
      `(m.created_at, m.id) < ($${params.length - 1}::timestamptz, $${params.length}::uuid)`,
    );
  }

  params.push(limit + 1);
  const res = await db.query<MembershipDbRow>(
    `SELECT ${MEMBERSHIP_SELECT_COLS}
     FROM memberships m
     JOIN persons p ON p.id = m.person_id
     WHERE ${conditions.join(' AND ')}
     ORDER BY m.created_at DESC, m.id DESC
     LIMIT $${params.length}`,
    params,
  );

  const items = res.rows.map(mapMembership);
  return buildCursorPage(items, limit, (item) => ({
    createdAt: item.createdAt,
    id: item.id,
  }));
}

const isoDateSchema = z
  .string()
  .trim()
  .regex(/^\d{4}-\d{2}-\d{2}$/, 'Date must be in YYYY-MM-DD format.')
  .refine((val) => {
    const parsed = new Date(`${val}T00:00:00.000Z`);
    return !Number.isNaN(parsed.getTime()) && parsed.toISOString().slice(0, 10) === val;
  }, 'Invalid calendar date.');

const createMembershipSchema = z
  .object({
    personId: z.string().uuid(),
    paidUntil: isoDateSchema.nullable().optional(),
    amountBdt: z.number().int().min(1).optional(),
    paymentMethod: z.enum(['cash', 'bkash', 'nagad', 'bank', 'other']).default('cash'),
    reference: nfcTrimmedString(0, 120).default(''),
  })
  .strict();

const updateMembershipSchema = z
  .object({
    status: z.enum(['active', 'expired', 'revoked']).optional(),
    paidUntil: isoDateSchema.nullable().optional(),
  })
  .strict();

export async function recordMembership(
  pool: pg.Pool,
  actorPersonId: string,
  rawBody: unknown,
): Promise<{ membership: MembershipItem; payment: MembershipPaymentItem }> {
  const data = createMembershipSchema.parse(rawBody);
  const settings = await getPublicSettings(pool);
  const amountBdt = data.amountBdt ?? settings.membershipFeeBdt;

  const result = await withTransaction(async (client) => {
    const personRes = await client.query<{ id: string }>(
      `SELECT id FROM persons WHERE id = $1 FOR UPDATE`,
      [data.personId],
    );
    if (!personRes.rows[0]) {
      throw new NotFoundError('person_not_found', 'Person not found.');
    }

    const existingRes = await client.query<{
      id: string;
      member_code: string;
      paid_until: string | null;
    }>(
      `SELECT id, member_code, TO_CHAR(paid_until, 'YYYY-MM-DD') AS paid_until
       FROM memberships
       WHERE person_id = $1
       FOR UPDATE`,
      [data.personId],
    );

    const existing = existingRes.rows[0];
    let membershipId: string;
    let memberCode: string;

    if (existing) {
      const nextPaidUntil = data.paidUntil !== undefined ? data.paidUntil : existing.paid_until;
      await client.query(
        `UPDATE memberships
         SET status = 'active',
             paid_until = $1::date,
             granted_by_person_id = $2
         WHERE id = $3`,
        [nextPaidUntil, actorPersonId, existing.id],
      );
      membershipId = existing.id;
      memberCode = existing.member_code;
    } else {
      const year = new Date().getUTCFullYear();
      const seqRes = await client.query<{ code_suffix: string }>(
        `SELECT LPAD(nextval('member_code_seq')::text, 4, '0') AS code_suffix`,
      );
      const suffix = seqRes.rows[0]?.code_suffix;
      if (!suffix) {
        throw new Error('Failed to generate member_code_seq.');
      }
      memberCode = `SWE-${year}-${suffix}`;

      const insertMemRes = await client.query<{ id: string }>(
        `INSERT INTO memberships (person_id, member_code, status, paid_until, granted_by_person_id)
         VALUES ($1, $2, 'active', $3::date, $4)
         RETURNING id`,
        [data.personId, memberCode, data.paidUntil ?? null, actorPersonId],
      );
      membershipId = insertMemRes.rows[0]!.id;
    }

    const paymentRes = await client.query<PaymentDbRow>(
      `INSERT INTO membership_payments (
         membership_id, person_id, amount_bdt, payment_method, reference, recorded_by_person_id
       ) VALUES ($1, $2, $3, $4, $5, $6)
       RETURNING id, membership_id, person_id, amount_bdt, payment_method, reference, paid_at`,
      [
        membershipId,
        data.personId,
        amountBdt,
        data.paymentMethod,
        data.reference,
        actorPersonId,
      ],
    );
    const payment = mapPayment(paymentRes.rows[0]!);

    await recordAuditLog(client, {
      actorPersonId,
      action: 'membership.payment.record',
      targetType: 'membership',
      targetId: membershipId,
      metadata: {
        personId: data.personId,
        memberCode,
        amountBdt,
        paymentMethod: data.paymentMethod,
        reactivated: Boolean(existing),
      },
    });

    return { membershipId, payment };
  }, pool);

  const membership = await getMembershipById(pool, result.membershipId);
  return { membership, payment: result.payment };
}

export async function updateMembership(
  pool: pg.Pool,
  actorPersonId: string,
  membershipId: string,
  rawBody: unknown,
): Promise<MembershipItem> {
  const validId = uuidSchema.parse(membershipId);
  const data = updateMembershipSchema.parse(rawBody);

  await withTransaction(async (client) => {
    const existingRes = await client.query<{
      id: string;
      status: MembershipStatus;
      paid_until: string | null;
    }>(
      `SELECT id, status, TO_CHAR(paid_until, 'YYYY-MM-DD') AS paid_until
       FROM memberships
       WHERE id = $1
       FOR UPDATE`,
      [validId],
    );
    const existing = existingRes.rows[0];
    if (!existing) {
      throw new NotFoundError('membership_not_found', 'Membership not found.');
    }

    const nextStatus = data.status ?? existing.status;
    const nextPaidUntil = data.paidUntil !== undefined ? data.paidUntil : existing.paid_until;

    await client.query(
      `UPDATE memberships
       SET status = $1,
           paid_until = $2::date
       WHERE id = $3`,
      [nextStatus, nextPaidUntil, validId],
    );

    await recordAuditLog(client, {
      actorPersonId,
      action: 'membership.update',
      targetType: 'membership',
      targetId: validId,
      metadata: { status: nextStatus, paidUntil: nextPaidUntil },
    });
  }, pool);

  return getMembershipById(pool, validId);
}
