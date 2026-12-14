import type pg from 'pg';
import { withTransaction } from '../db/pool.js';
import { UnprocessableError } from '../lib/errors.js';
import type { IdentitySettings } from '../lib/identity.js';
import { recordAuditLog, type DbQueryable } from './audit.service.js';

export interface PublicSettings extends IdentitySettings {
  membershipFeeBdt: number;
  concernOverdueDays: number;
  updatedAt: string;
}

export interface UpdateIdentitySettingsInput {
  studentEmailDomain?: string;
  studentDeptCode?: string;
  minSessionYear?: number;
  rollMin?: number;
  rollMax?: number;
  facultyEmailDomain?: string;
  facultyDeptCodes?: string[];
  membershipFeeBdt?: number;
  concernOverdueDays?: number;
}

interface AppSettingsDbRow {
  student_email_domain: string;
  student_dept_code: string;
  min_session_year: number;
  roll_min: number;
  roll_max: number;
  faculty_email_domain: string;
  faculty_dept_codes: string[];
  membership_fee_bdt: number;
  concern_overdue_days: number;
  updated_at: Date | string;
}

function mapRow(row: AppSettingsDbRow): PublicSettings {
  return {
    studentEmailDomain: row.student_email_domain,
    studentDeptCode: row.student_dept_code,
    minSessionYear: row.min_session_year,
    rollMin: row.roll_min,
    rollMax: row.roll_max,
    facultyEmailDomain: row.faculty_email_domain,
    facultyDeptCodes: row.faculty_dept_codes,
    membershipFeeBdt: row.membership_fee_bdt,
    concernOverdueDays: row.concern_overdue_days,
    updatedAt:
      row.updated_at instanceof Date
        ? row.updated_at.toISOString()
        : new Date(row.updated_at).toISOString(),
  };
}

export async function getPublicSettings(db: DbQueryable): Promise<PublicSettings> {
  const result = await db.query<AppSettingsDbRow>(
    `SELECT student_email_domain, student_dept_code, min_session_year,
            roll_min, roll_max, faculty_email_domain, faculty_dept_codes,
            membership_fee_bdt, concern_overdue_days, updated_at
     FROM app_settings
     WHERE id = 1`,
  );
  const row = result.rows[0];
  if (!row) {
    throw new Error('app_settings singleton row (id = 1) is missing.');
  }
  return mapRow(row);
}

export async function updateIdentitySettings(
  pool: pg.Pool,
  actorPersonId: string,
  input: UpdateIdentitySettingsInput,
): Promise<PublicSettings> {
  return withTransaction(async (client) => {
    const currentRes = await client.query<AppSettingsDbRow>(
      `SELECT student_email_domain, student_dept_code, min_session_year,
              roll_min, roll_max, faculty_email_domain, faculty_dept_codes,
              membership_fee_bdt, concern_overdue_days, updated_at
       FROM app_settings
       WHERE id = 1
       FOR UPDATE`,
    );
    const current = currentRes.rows[0];
    if (!current) {
      throw new Error('app_settings singleton row (id = 1) is missing.');
    }

    const nextRollMin = input.rollMin ?? current.roll_min;
    const nextRollMax = input.rollMax ?? current.roll_max;
    if (nextRollMax < nextRollMin) {
      throw new UnprocessableError(
        'invalid_roll_range',
        'rollMax must be greater than or equal to rollMin.',
      );
    }

    const nextFacultyDeptCodes = input.facultyDeptCodes
      ? Array.from(new Set(input.facultyDeptCodes.map((c) => c.toLowerCase())))
      : current.faculty_dept_codes;

    const updatedRes = await client.query<AppSettingsDbRow>(
      `UPDATE app_settings
       SET student_email_domain = $1,
           student_dept_code = $2,
           min_session_year = $3,
           roll_min = $4,
           roll_max = $5,
           faculty_email_domain = $6,
           faculty_dept_codes = $7,
           membership_fee_bdt = $8,
           concern_overdue_days = $9,
           updated_by_person_id = $10
       WHERE id = 1
       RETURNING student_email_domain, student_dept_code, min_session_year,
                 roll_min, roll_max, faculty_email_domain, faculty_dept_codes,
                 membership_fee_bdt, concern_overdue_days, updated_at`,
      [
        (input.studentEmailDomain ?? current.student_email_domain).toLowerCase(),
        input.studentDeptCode ?? current.student_dept_code,
        input.minSessionYear ?? current.min_session_year,
        nextRollMin,
        nextRollMax,
        (input.facultyEmailDomain ?? current.faculty_email_domain).toLowerCase(),
        nextFacultyDeptCodes,
        input.membershipFeeBdt ?? current.membership_fee_bdt,
        input.concernOverdueDays ?? current.concern_overdue_days,
        actorPersonId,
      ],
    );

    const updated = updatedRes.rows[0];
    if (!updated) {
      throw new Error('Failed to update app_settings.');
    }

    await recordAuditLog(client, {
      actorPersonId,
      action: 'settings.identity.update',
      targetType: 'app_settings',
      targetId: '1',
      metadata: {
        updatedFields: Object.keys(input),
      },
    });

    return mapRow(updated);
  }, pool);
}
