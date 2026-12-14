import zxcvbn from 'zxcvbn';
import { BadRequestError, UnprocessableError } from './errors.js';

export type PersonKind = 'student' | 'faculty' | 'alumni';
export type UserStatus = 'unverified' | 'pending_approval' | 'active' | 'suspended';
export type PersonRole = 'admin' | 'moderator' | 'advisor';

export interface IdentitySettings {
  studentEmailDomain: string;
  studentDeptCode: string;
  minSessionYear: number;
  rollMin: number;
  rollMax: number;
  facultyEmailDomain: string;
  facultyDeptCodes: string[];
}

export const DEFAULT_IDENTITY_SETTINGS: IdentitySettings = {
  studentEmailDomain: 'student.sust.edu',
  studentDeptCode: '831',
  minSessionYear: 2016,
  rollMin: 1,
  rollMax: 999,
  facultyEmailDomain: 'sust.edu',
  facultyDeptCodes: ['swe', 'iict', 'cse'],
};

export interface ClassifiedEmail {
  kind: PersonKind;
  email: string;
  regNo: string | null;
  session: string | null;
  deptCode: string | null;
}

const COMMON_PASSWORDS = new Set<string>([
  '1234567890',
  '12345678901',
  '123456789012',
  'password123',
  'password1234',
  'qwerty12345',
  'qwertyuiop',
  'admin123456',
  'letmein1234',
  'welcome1234',
  'sustswe2024',
  'sustswe2025',
  'sustswe2026',
  'iloveyou123',
  'football123',
  'monkey12345',
  'dragon12345',
  'passw0rd123',
  'abc12345678',
  '0000000000',
  '1111111111',
]);

function escapeRegex(value: string): string {
  return value.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
}

export function deriveSessionFromYear(year: number): string {
  const nextShort = String((year + 1) % 100).padStart(2, '0');
  return `${year}-${nextShort}`;
}

export function normalizeEmail(raw: string): string {
  if (typeof raw !== 'string') {
    throw new UnprocessableError('invalid_email', 'Email must be a string.');
  }
  const normalized = raw.normalize('NFC').trim().toLowerCase();
  if (normalized.length === 0 || normalized.length > 254) {
    throw new UnprocessableError('invalid_email', 'Email must be between 1 and 254 characters.');
  }
  if (/\s/.test(normalized)) {
    throw new UnprocessableError('invalid_email', 'Email must not contain whitespace.');
  }
  if (normalized.includes('+')) {
    throw new UnprocessableError('invalid_email', 'Email subaddressing ("+") is not allowed.');
  }
  const atIndex = normalized.indexOf('@');
  if (atIndex <= 0 || atIndex !== normalized.lastIndexOf('@') || atIndex === normalized.length - 1) {
    throw new UnprocessableError('invalid_email', 'Email address is malformed.');
  }
  return normalized;
}

export function classifyEmail(
  rawEmail: string,
  settings: IdentitySettings = DEFAULT_IDENTITY_SETTINGS,
  currentYear: number = new Date().getUTCFullYear(),
): ClassifiedEmail {
  const email = normalizeEmail(rawEmail);
  const atIndex = email.indexOf('@');
  const domainPart = email.slice(atIndex + 1);
  const studentDomain = settings.studentEmailDomain.toLowerCase();
  const facultyDomain = settings.facultyEmailDomain.toLowerCase();

  // Check student domain explicitly so malformed @student.sust.edu never falls back to alumni
  if (domainPart === studentDomain) {
    const studentRegex = new RegExp(
      `^(?<year>\\d{4})(?<dept>\\d{3})(?<roll>\\d{3})@${escapeRegex(studentDomain)}$`,
    );
    const match = studentRegex.exec(email);
    if (!match?.groups) {
      throw new UnprocessableError(
        'invalid_student_email',
        `Student email must follow YYYY${settings.studentDeptCode}RRR@${studentDomain}.`,
      );
    }

    const yearStr = match.groups.year ?? '';
    const deptStr = match.groups.dept ?? '';
    const rollStr = match.groups.roll ?? '';
    const year = Number.parseInt(yearStr, 10);
    const roll = Number.parseInt(rollStr, 10);

    if (deptStr !== settings.studentDeptCode) {
      throw new UnprocessableError(
        'invalid_student_email',
        `Student email department code must be ${settings.studentDeptCode}.`,
      );
    }
    if (year < settings.minSessionYear || year > currentYear) {
      throw new UnprocessableError(
        'invalid_student_email',
        `Student admission year must be between ${settings.minSessionYear} and ${currentYear}.`,
      );
    }
    if (roll < settings.rollMin || roll > settings.rollMax) {
      throw new UnprocessableError(
        'invalid_student_email',
        `Student roll number must be between ${String(settings.rollMin).padStart(3, '0')} and ${String(settings.rollMax).padStart(3, '0')}.`,
      );
    }

    return {
      kind: 'student',
      email,
      regNo: `${yearStr}${deptStr}${rollStr}`,
      session: deriveSessionFromYear(year),
      deptCode: null,
    };
  }

  // Check faculty domain explicitly so malformed @sust.edu never falls back to alumni
  if (domainPart === facultyDomain) {
    const facultyRegex = new RegExp(
      `^(?<prefix>[a-z][a-z0-9._-]{1,39})-(?<dept>[a-z]{2,10})@${escapeRegex(facultyDomain)}$`,
    );
    const match = facultyRegex.exec(email);
    if (!match?.groups) {
      throw new UnprocessableError(
        'invalid_faculty_email',
        `Faculty email must follow <name>-<dept>@${facultyDomain}.`,
      );
    }

    const dept = (match.groups.dept ?? '').toLowerCase();
    const allowedDepts = settings.facultyDeptCodes.map((d) => d.toLowerCase());
    if (!allowedDepts.includes(dept)) {
      throw new UnprocessableError(
        'invalid_faculty_email',
        `Faculty department code "${dept}" is not allowed (expected one of: ${allowedDepts.join(', ')}).`,
      );
    }

    return {
      kind: 'faculty',
      email,
      regNo: null,
      session: null,
      deptCode: dept,
    };
  }

  // External alumni email
  const genericEmailRegex = /^[a-z0-9._-]+@[a-z0-9.-]+\.[a-z]{2,}$/;
  if (!genericEmailRegex.test(email) || email.includes('..') || domainPart.startsWith('.') || domainPart.endsWith('.')) {
    throw new UnprocessableError('invalid_email', 'Email address format is invalid.');
  }

  return {
    kind: 'alumni',
    email,
    regNo: null,
    session: null,
    deptCode: null,
  };
}

export function validateAlumniRegNo(
  rawRegNo: string,
  settings: IdentitySettings = DEFAULT_IDENTITY_SETTINGS,
  currentYear: number = new Date().getUTCFullYear(),
): { regNo: string; session: string } {
  const regNo = rawRegNo.normalize('NFC').trim();
  const regex = new RegExp(`^(?<year>\\d{4})(?<dept>${escapeRegex(settings.studentDeptCode)})(?<roll>\\d{3})$`);
  const match = regex.exec(regNo);
  if (!match?.groups) {
    throw new UnprocessableError(
      'invalid_reg_no',
      `Registration number must follow YYYY${settings.studentDeptCode}RRR.`,
    );
  }

  const year = Number.parseInt(match.groups.year ?? '', 10);
  const roll = Number.parseInt(match.groups.roll ?? '', 10);

  if (year < settings.minSessionYear || year > currentYear) {
    throw new UnprocessableError(
      'invalid_reg_no',
      `Registration year must be between ${settings.minSessionYear} and ${currentYear}.`,
    );
  }
  if (roll < settings.rollMin || roll > settings.rollMax) {
    throw new UnprocessableError(
      'invalid_reg_no',
      `Roll number must be between ${String(settings.rollMin).padStart(3, '0')} and ${String(settings.rollMax).padStart(3, '0')}.`,
    );
  }

  return {
    regNo,
    session: deriveSessionFromYear(year),
  };
}

export function validatePassword(rawPassword: string, userInputs: string[] = []): string {
  if (typeof rawPassword !== 'string') {
    throw new BadRequestError('weak_password', 'Password must be a string.');
  }
  const password = rawPassword.normalize('NFC');
  if (password.length < 10 || password.length > 128) {
    throw new BadRequestError(
      'weak_password',
      'Password must be between 10 and 128 characters.',
    );
  }
  const lowered = password.toLowerCase();
  if (COMMON_PASSWORDS.has(lowered)) {
    throw new BadRequestError(
      'weak_password',
      'Password is too common. Choose a stronger passphrase.',
    );
  }

  const sanitizedInputs = userInputs
    .map((item) => item.normalize('NFC').trim())
    .filter((item) => item.length > 0);
  const evaluation = zxcvbn(password, sanitizedInputs);
  if (evaluation.score < 3) {
    throw new BadRequestError(
      'weak_password',
      'Password is too weak. Use a longer passphrase with varied words or characters.',
    );
  }

  return password;
}
