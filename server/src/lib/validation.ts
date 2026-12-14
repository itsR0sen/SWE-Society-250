import net from 'node:net';
import { z } from 'zod';
import { UnprocessableError } from './errors.js';
import type { PersonKind } from './identity.js';

export function nfcTrimmedString(minLength = 0, maxLength = 5000): z.ZodType<string> {
  return z
    .string()
    .transform((val) => val.normalize('NFC').trim())
    .refine((val) => val.length >= minLength, {
      message: `Must be at least ${minLength} character(s).`,
    })
    .refine((val) => val.length <= maxLength, {
      message: `Must be at most ${maxLength} character(s).`,
    });
}

export const uuidSchema = z.string().uuid();

function isPrivateOrLoopbackIPv4(ip: string): boolean {
  const parts = ip.split('.').map((p) => Number.parseInt(p, 10));
  if (parts.length !== 4 || parts.some((n) => Number.isNaN(n) || n < 0 || n > 255)) {
    return true;
  }
  const [a, b] = parts as [number, number, number, number];
  if (a === 0 || a === 10 || a === 127) return true;
  if (a === 169 && b === 254) return true;
  if (a === 172 && b >= 16 && b <= 31) return true;
  if (a === 192 && b === 168) return true;
  if (a === 100 && b >= 64 && b <= 127) return true;
  return false;
}

function parseIPv6Hextets(ip: string): number[] | null {
  const clean = ip.split('%')[0] ?? '';
  const doubleColonParts = clean.split('::');
  if (doubleColonParts.length > 2) {
    return null;
  }

  const expandPart = (part: string): number[] | null => {
    if (part === '') return [];
    const tokens = part.split(':');
    const out: number[] = [];
    for (let i = 0; i < tokens.length; i += 1) {
      const tok = tokens[i]!;
      if (tok.includes('.')) {
        if (i !== tokens.length - 1) return null;
        const v4 = tok.split('.').map((n) => Number.parseInt(n, 10));
        if (v4.length !== 4 || v4.some((n) => Number.isNaN(n) || n < 0 || n > 255)) {
          return null;
        }
        out.push(((v4[0]! << 8) | v4[1]!) & 0xffff);
        out.push(((v4[2]! << 8) | v4[3]!) & 0xffff);
      } else {
        if (!/^[0-9a-f]{1,4}$/i.test(tok)) return null;
        out.push(Number.parseInt(tok, 16));
      }
    }
    return out;
  };

  if (doubleColonParts.length === 1) {
    const hextets = expandPart(doubleColonParts[0]!);
    return hextets && hextets.length === 8 ? hextets : null;
  }

  const left = expandPart(doubleColonParts[0]!);
  const right = expandPart(doubleColonParts[1]!);
  if (!left || !right) return null;
  const missing = 8 - (left.length + right.length);
  if (missing < 1) return null;
  return [...left, ...new Array<number>(missing).fill(0), ...right];
}

function isPrivateOrLoopbackHost(rawHost: string): boolean {
  const host = rawHost.toLowerCase().replace(/^\[|\]$/g, '').replace(/\.+$/, '');
  if (!host) {
    return true;
  }
  if (
    host === 'localhost' ||
    host.endsWith('.localhost') ||
    host.endsWith('.local') ||
    host.endsWith('.internal') ||
    host === 'ip6-localhost' ||
    host === 'ip6-loopback'
  ) {
    return true;
  }

  const ipVersion = net.isIP(host);
  if (ipVersion === 4) {
    return isPrivateOrLoopbackIPv4(host);
  }
  if (ipVersion === 6 || host.includes(':')) {
    const h = parseIPv6Hextets(host);
    if (!h) return true;
    const isAllZeroPrefix = h[0] === 0 && h[1] === 0 && h[2] === 0 && h[3] === 0 && h[4] === 0;
    // Unspecified :: or loopback ::1
    if (isAllZeroPrefix && h[5] === 0 && h[6] === 0 && (h[7] === 0 || h[7] === 1)) {
      return true;
    }
    // IPv4-mapped (::ffff:0:0/96), IPv4-compatible (::/96), NAT64 (64:ff9b::/96, 64:ff9b:1::/48)
    const isEmbeddedV4 =
      (isAllZeroPrefix && (h[5] === 0xffff || h[5] === 0)) ||
      (h[0] === 0x0064 && h[1] === 0xff9b && (h[2] === 0 || h[2] === 0x0001) && h[3] === 0 && h[4] === 0 && h[5] === 0);
    if (isEmbeddedV4) {
      const v4 = `${(h[6]! >> 8) & 0xff}.${h[6]! & 0xff}.${(h[7]! >> 8) & 0xff}.${h[7]! & 0xff}`;
      return isPrivateOrLoopbackIPv4(v4);
    }
    // Unique local fc00::/7
    if ((h[0]! & 0xfe00) === 0xfc00) return true;
    // Link-local fe80::/10
    if ((h[0]! & 0xffc0) === 0xfe80) return true;
    // Multicast ff00::/8
    if ((h[0]! & 0xff00) === 0xff00) return true;
  }
  return false;
}

export function isSafeHttpsUrl(raw: string): boolean {
  try {
    const parsed = new URL(raw);
    if (parsed.protocol !== 'https:') {
      return false;
    }
    if (parsed.username !== '' || parsed.password !== '') {
      return false;
    }
    if (!parsed.hostname || isPrivateOrLoopbackHost(parsed.hostname)) {
      return false;
    }
    return true;
  } catch {
    return false;
  }
}

export const safeHttpsUrl = z
  .string()
  .transform((val) => val.normalize('NFC').trim())
  .refine((val) => val.length > 0 && val.length <= 500, {
    message: 'URL must be between 1 and 500 characters.',
  })
  .refine((val) => isSafeHttpsUrl(val), {
    message: 'Must be a valid public HTTPS URL.',
  });

export const optionalSafeHttpsUrlOrEmpty = z
  .string()
  .transform((val) => val.normalize('NFC').trim())
  .refine((val) => val.length <= 500, {
    message: 'URL must be at most 500 characters.',
  })
  .refine((val) => val === '' || isSafeHttpsUrl(val), {
    message: 'Must be a valid public HTTPS URL.',
  });

export const socialLinksSchema = z
  .object({
    github: safeHttpsUrl.optional(),
    linkedin: safeHttpsUrl.optional(),
    website: safeHttpsUrl.optional(),
    codeforces: safeHttpsUrl.optional(),
  })
  .strict();

export function parseKindScopedBody<T extends z.ZodRawShape>(
  kind: PersonKind,
  schema: z.ZodObject<T>,
  rawBody: unknown,
): z.infer<z.ZodObject<T>> {
  if (typeof rawBody !== 'object' || rawBody === null || Array.isArray(rawBody)) {
    throw new UnprocessableError('invalid_fields_for_kind', `Invalid payload for ${kind}.`);
  }

  const allowedKeys = new Set(Object.keys(schema.shape));
  const inputKeys = Object.keys(rawBody as Record<string, unknown>);
  const disallowedKeys = inputKeys.filter((k) => !allowedKeys.has(k));

  if (disallowedKeys.length > 0) {
    throw new UnprocessableError(
      'invalid_fields_for_kind',
      `Fields [${disallowedKeys.join(', ')}] are not permitted for ${kind}.`,
      { kind, disallowedFields: disallowedKeys },
    );
  }

  return schema.parse(rawBody);
}
