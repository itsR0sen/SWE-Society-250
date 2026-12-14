import { z } from 'zod';
import { BadRequestError } from './errors.js';

export const DEFAULT_PAGE_LIMIT = 20;
export const MAX_PAGE_LIMIT = 50;

export interface CursorPage<T> {
  items: T[];
  nextCursor: string | null;
  hasMore: boolean;
}

export function encodeCursor(payload: Record<string, unknown>): string {
  return Buffer.from(JSON.stringify(payload), 'utf8').toString('base64url');
}

export function decodeCursor<T>(cursor: string, schema: z.ZodType<T>): T {
  let rawJson: string;
  try {
    rawJson = Buffer.from(cursor, 'base64url').toString('utf8');
  } catch {
    throw new BadRequestError('invalid_cursor', 'Invalid pagination cursor.');
  }

  let parsed: unknown;
  try {
    parsed = JSON.parse(rawJson);
  } catch {
    throw new BadRequestError('invalid_cursor', 'Invalid pagination cursor.');
  }

  const result = schema.safeParse(parsed);
  if (!result.success) {
    throw new BadRequestError('invalid_cursor', 'Invalid pagination cursor.');
  }
  return result.data;
}

const paginationQuerySchema = z.object({
  cursor: z.string().min(1).max(512).optional(),
  limit: z.coerce.number().int().min(1).max(MAX_PAGE_LIMIT).default(DEFAULT_PAGE_LIMIT),
});

export function parsePaginationQuery(query: Record<string, unknown>): {
  cursor?: string;
  limit: number;
} {
  return paginationQuerySchema.parse(query);
}

export function buildCursorPage<T>(
  rows: readonly T[],
  limit: number,
  getCursorPayload: (lastItem: T) => Record<string, unknown>,
): CursorPage<T> {
  const hasMore = rows.length > limit;
  const items = hasMore ? rows.slice(0, limit) : [...rows];
  const last = items[items.length - 1];
  const nextCursor = hasMore && last !== undefined ? encodeCursor(getCursorPayload(last)) : null;

  return {
    items,
    nextCursor,
    hasMore,
  };
}
