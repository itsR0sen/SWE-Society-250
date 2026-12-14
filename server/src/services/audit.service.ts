import type pg from 'pg';

export type DbQueryable = pg.Pool | pg.PoolClient;

export interface AuditLogInput {
  actorPersonId: string | null;
  action: string;
  targetType: string;
  targetId: string;
  metadata?: Record<string, unknown>;
}

export async function recordAuditLog(db: DbQueryable, input: AuditLogInput): Promise<void> {
  await db.query(
    `INSERT INTO audit_log (actor_person_id, action, target_type, target_id, metadata)
     VALUES ($1, $2, $3, $4, $5::jsonb)`,
    [
      input.actorPersonId,
      input.action,
      input.targetType,
      input.targetId,
      JSON.stringify(input.metadata ?? {}),
    ],
  );
}
