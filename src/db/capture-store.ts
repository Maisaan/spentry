import type { Database } from './database';

/** `password` means the purchase SMS never came and the purchase was logged from its payment password. */
export type SmsPurchase = {
  merchant: string;
  occurredAt: string;
  receivedAt: string;
  loggedBy: 'automation' | 'pasted' | 'password';
};

export function listSmsPurchasesSince(db: Database, since: Date): Promise<SmsPurchase[]> {
  return db.getAllAsync<SmsPurchase>(
    `SELECT COALESCE(p.display_name, t.merchant) AS merchant, t.occurred_at AS occurredAt, s.received_at AS receivedAt,
            CASE WHEN s.was_pasted THEN 'pasted' WHEN t.approval_code IS NULL THEN 'password' ELSE 'automation' END
              AS loggedBy
     FROM transactions t
     JOIN sms_messages s ON s.id = t.sms_id
     LEFT JOIN merchant_profiles p ON p.merchant_in_sms = t.merchant
     WHERE t.kind = 'card' AND julianday(t.occurred_at) >= julianday(?)
     ORDER BY julianday(t.occurred_at) DESC, t.id DESC`,
    since.toISOString(),
  );
}
