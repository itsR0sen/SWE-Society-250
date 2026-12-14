import './helpers/testEnv.js';
import { describe, expect, it } from 'vitest';
import { BadRequestError, UnprocessableError } from '../src/lib/errors.js';
import {
  classifyEmail,
  DEFAULT_IDENTITY_SETTINGS,
  normalizeEmail,
  validateAlumniRegNo,
  validatePassword,
} from '../src/lib/identity.js';
import { isSafeHttpsUrl } from '../src/lib/validation.js';

describe('identity.ts — Authoritative Section 3.4 Test Vectors', () => {
  const fixedYear = 2026;

  it('classifies valid student email and derives regNo + session', () => {
    const res = classifyEmail('2023831042@student.sust.edu', DEFAULT_IDENTITY_SETTINGS, fixedYear);
    expect(res).toEqual({
      kind: 'student',
      email: '2023831042@student.sust.edu',
      regNo: '2023831042',
      session: '2023-24',
      deptCode: null,
    });
  });

  it('normalizes whitespace and uppercase student email', () => {
    const res = classifyEmail('  2022831001@STUDENT.SUST.EDU ', DEFAULT_IDENTITY_SETTINGS, fixedYear);
    expect(res).toEqual({
      kind: 'student',
      email: '2022831001@student.sust.edu',
      regNo: '2022831001',
      session: '2022-23',
      deptCode: null,
    });
  });

  it('rejects student roll 000 (roll_min = 1)', () => {
    expect(() =>
      classifyEmail('2023831000@student.sust.edu', DEFAULT_IDENTITY_SETTINGS, fixedYear),
    ).toThrow(UnprocessableError);
  });

  it('rejects student email with wrong dept code (331 != 831)', () => {
    expect(() =>
      classifyEmail('2023331042@student.sust.edu', DEFAULT_IDENTITY_SETTINGS, fixedYear),
    ).toThrow(UnprocessableError);
  });

  it('rejects student email with year < 2016', () => {
    expect(() =>
      classifyEmail('2014831001@student.sust.edu', DEFAULT_IDENTITY_SETTINGS, fixedYear),
    ).toThrow(UnprocessableError);
  });

  it('rejects student email with future year > currentYear', () => {
    expect(() =>
      classifyEmail('2099831001@student.sust.edu', DEFAULT_IDENTITY_SETTINGS, fixedYear),
    ).toThrow(UnprocessableError);
  });

  it('rejects student email with + subaddressing', () => {
    expect(() =>
      classifyEmail('2023831042+alias@student.sust.edu', DEFAULT_IDENTITY_SETTINGS, fixedYear),
    ).toThrow(UnprocessableError);
  });

  it('classifies faculty email john.doe-iict@sust.edu', () => {
    const res = classifyEmail('john.doe-iict@sust.edu', DEFAULT_IDENTITY_SETTINGS, fixedYear);
    expect(res).toEqual({
      kind: 'faculty',
      email: 'john.doe-iict@sust.edu',
      regNo: null,
      session: null,
      deptCode: 'iict',
    });
  });

  it('classifies faculty email prof_x-swe@sust.edu', () => {
    const res = classifyEmail('prof_x-swe@sust.edu', DEFAULT_IDENTITY_SETTINGS, fixedYear);
    expect(res).toEqual({
      kind: 'faculty',
      email: 'prof_x-swe@sust.edu',
      regNo: null,
      session: null,
      deptCode: 'swe',
    });
  });

  it('rejects faculty email with disallowed dept code (bad-phy@sust.edu)', () => {
    expect(() =>
      classifyEmail('bad-phy@sust.edu', DEFAULT_IDENTITY_SETTINGS, fixedYear),
    ).toThrow(UnprocessableError);
  });

  it('rejects @sust.edu email missing -dept suffix (user@sust.edu)', () => {
    expect(() =>
      classifyEmail('user@sust.edu', DEFAULT_IDENTITY_SETTINGS, fixedYear),
    ).toThrow(UnprocessableError);
  });

  it('classifies non-SUST email farhana.dev@gmail.com as alumni', () => {
    const res = classifyEmail('farhana.dev@gmail.com', DEFAULT_IDENTITY_SETTINGS, fixedYear);
    expect(res).toEqual({
      kind: 'alumni',
      email: 'farhana.dev@gmail.com',
      regNo: null,
      session: null,
      deptCode: null,
    });
  });

  it('rejects non-SUST email with + subaddressing (farhana+tag@gmail.com)', () => {
    expect(() =>
      classifyEmail('farhana+tag@gmail.com', DEFAULT_IDENTITY_SETTINGS, fixedYear),
    ).toThrow(UnprocessableError);
  });

  it('rejects emails containing internal whitespace', () => {
    expect(() => normalizeEmail('bad user@gmail.com')).toThrow(UnprocessableError);
  });

  it('validates alumni registration numbers and rejects invalid batches/rolls', () => {
    expect(validateAlumniRegNo('2018831025', DEFAULT_IDENTITY_SETTINGS, fixedYear)).toEqual({
      regNo: '2018831025',
      session: '2018-19',
    });
    expect(() =>
      validateAlumniRegNo('2015831025', DEFAULT_IDENTITY_SETTINGS, fixedYear),
    ).toThrow(UnprocessableError);
    expect(() =>
      validateAlumniRegNo('2018831000', DEFAULT_IDENTITY_SETTINGS, fixedYear),
    ).toThrow(UnprocessableError);
  });

  it('enforces password policy (length 10..128, common list, zxcvbn >= 3)', () => {
    expect(() => validatePassword('short123')).toThrow(BadRequestError);
    expect(() => validatePassword('password123')).toThrow(BadRequestError);
    expect(() => validatePassword('2023831042', ['2023831042@student.sust.edu'])).toThrow(
      BadRequestError,
    );
    expect(validatePassword('Correct!Horse#Battery99', ['2023831042@student.sust.edu'])).toBe(
      'Correct!Horse#Battery99',
    );
  });

  it('validates safeHttpsUrl against SSRF / private / non-HTTPS hosts', () => {
    expect(isSafeHttpsUrl('https://github.com/sust-swe')).toBe(true);
    expect(isSafeHttpsUrl('https://[2606:4700:4700::1111]/dns-query')).toBe(true);
    expect(isSafeHttpsUrl('http://github.com/sust-swe')).toBe(false);
    expect(isSafeHttpsUrl('https://localhost:3000/test')).toBe(false);
    expect(isSafeHttpsUrl('https://localhost./admin')).toBe(false);
    expect(isSafeHttpsUrl('https://foo.localhost./internal')).toBe(false);
    expect(isSafeHttpsUrl('https://metadata.google.internal./computeMetadata/v1/')).toBe(false);
    expect(isSafeHttpsUrl('https://127.0.0.1/admin')).toBe(false);
    expect(isSafeHttpsUrl('https://10.0.0.1/internal')).toBe(false);
    expect(isSafeHttpsUrl('https://192.168.1.1/router')).toBe(false);
    expect(isSafeHttpsUrl('https://169.254.169.254/latest/meta-data')).toBe(false);
    expect(isSafeHttpsUrl('https://[::ffff:127.0.0.1]/admin')).toBe(false);
    expect(isSafeHttpsUrl('https://[::ffff:7f00:1]/admin')).toBe(false);
    expect(isSafeHttpsUrl('https://[::ffff:a9fe:a9fe]/latest/meta-data/')).toBe(false);
    expect(isSafeHttpsUrl('https://[0:0:0:0:0:ffff:127.0.0.1]/admin')).toBe(false);
    expect(isSafeHttpsUrl('https://[fe80::1]/')).toBe(false);
    expect(isSafeHttpsUrl('https://[fd00::1]/')).toBe(false);
    expect(isSafeHttpsUrl('https://user:pass@example.com')).toBe(false);
  });
});
