export type SqlParam = string | number | null;

export type Database = {
  execAsync(source: string): Promise<void>;
  runAsync(
    source: string,
    ...params: SqlParam[]
  ): Promise<{ changes: number; lastInsertRowId: number }>;
  getFirstAsync<T>(source: string, ...params: SqlParam[]): Promise<T | null>;
  getAllAsync<T>(source: string, ...params: SqlParam[]): Promise<T[]>;
  withTransactionAsync(task: () => Promise<void>): Promise<void>;
};

const MIGRATIONS = [
  `
  CREATE TABLE sms_messages (
    id INTEGER PRIMARY KEY,
    body TEXT NOT NULL UNIQUE,
    received_at TEXT NOT NULL
  );

  CREATE TABLE transactions (
    id INTEGER PRIMARY KEY,
    sms_id INTEGER NOT NULL UNIQUE REFERENCES sms_messages (id) ON DELETE CASCADE,
    bank TEXT NOT NULL,
    card_last4 TEXT NOT NULL,
    occurred_at TEXT NOT NULL,
    currency TEXT NOT NULL,
    amount_minor INTEGER NOT NULL,
    merchant TEXT NOT NULL,
    merchant_country TEXT,
    transaction_type TEXT,
    status TEXT NOT NULL,
    reference_no TEXT,
    approval_code TEXT NOT NULL
  );

  CREATE INDEX transactions_occurred_at ON transactions (occurred_at);
  `,
];

export async function migrateDatabase(db: Database): Promise<void> {
  await db.execAsync('PRAGMA journal_mode = WAL; PRAGMA foreign_keys = ON;');
  const appliedCount =
    (await db.getFirstAsync<{ user_version: number }>('PRAGMA user_version'))?.user_version ?? 0;

  for (let version = appliedCount; version < MIGRATIONS.length; version++) {
    await db.withTransactionAsync(async () => {
      await db.execAsync(MIGRATIONS[version]);
      await db.execAsync(`PRAGMA user_version = ${version + 1}`);
    });
  }
}
