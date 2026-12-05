import { effectiveRatio, isCompleteRatio, parseSplit, splitAmount, type Ratio, type Split } from '@/household/split';
import { shiftMonth, type Month } from '@/transactions/calendar';

import { writeTransaction, type Database } from './database';
import { listHouseholdCandidates, type HouseholdCandidate, type StoredTransaction } from './sms-store';

const PAYLOAD_VERSION = 1;
const SETTINGS_RECORD_NAME = 'Settings';

export type HouseholdRecordType = 'Entry' | 'Member' | 'Settings';
/** A null payload is a deletion. */
export type HouseholdRecord = { recordType: HouseholdRecordType; recordName: string; payload: string | null };
export type OutgoingRecord = HouseholdRecord & { revision: number };
export type RosterMember = { memberId: string; isHead: boolean; isActive: boolean };
export type InboundChange = ({ type: 'record' } & HouseholdRecord) | { type: 'roster'; members: RosterMember[] };

export type HouseholdMember = { memberId: string; displayName: string; isHead: boolean; isActive: boolean };
export type Household = {
  name: string;
  myMemberId: string;
  isHead: boolean;
  activatedAt: string | null;
  members: HouseholdMember[];
  savedRatio: Ratio;
  /** What a newly shared expense splits by. */
  ratio: Ratio;
};
export type HouseholdEntry = {
  recordName: string;
  memberId: string;
  memberName: string;
  isMine: boolean;
  occurredAt: string;
  kind: StoredTransaction['kind'];
  currency: string;
  amountMinor: number;
  title: string;
  category: string;
  split: Split | null;
  /** Set when the payer lent this money; how much has come back so far. */
  lentRepaidMinor: number | null;
};

type EntryProjection = Pick<
  HouseholdEntry,
  'occurredAt' | 'kind' | 'currency' | 'amountMinor' | 'title' | 'category' | 'lentRepaidMinor'
>;
type EntryPayload = EntryProjection & { v: number; memberId: string; split: Split | null };

type EntryRow = {
  record_name: string;
  member_id: string;
  is_local: number;
  occurred_at: string;
  kind: StoredTransaction['kind'];
  currency: string;
  amount_minor: number;
  title: string;
  category: string;
  split_json: string | null;
  lent_repaid_minor: number | null;
  is_deleted: number;
  local_revision: number;
  pushed_revision: number;
};

type HouseholdRow = {
  name: string;
  my_member_id: string;
  is_head: number;
  activated_at: string | null;
  settings_revision: number;
  settings_pushed_revision: number;
};

export async function startHousehold(
  db: Database,
  household: { name: string; myMemberId: string; isHead: boolean; myDisplayName: string },
): Promise<void> {
  await writeTransaction(db, async () => {
    if (await householdRow(db)) throw new Error('This phone is already in a household.');
    await db.runAsync(
      `INSERT INTO household (id, name, my_member_id, is_head, settings_revision) VALUES (1, ?, ?, ?, ?)`,
      household.name,
      household.myMemberId,
      household.isHead ? 1 : 0,
      household.isHead ? 1 : 0,
    );
    await db.runAsync(
      `INSERT INTO household_members (member_id, display_name, is_head, is_active, local_revision)
       VALUES (?, ?, ?, 1, 1)`,
      household.myMemberId,
      household.myDisplayName.trim(),
      household.isHead ? 1 : 0,
    );
  });
}

/** Forgets the household here; old visibility choices go too, so a later household starts private. */
export async function endHousehold(db: Database): Promise<void> {
  await writeTransaction(db, async () => {
    await db.execAsync(`
      DELETE FROM household_entries;
      DELETE FROM household_ratios;
      DELETE FROM household_members;
      DELETE FROM household;
      UPDATE transactions SET household_visibility = NULL, household_record_name = NULL
        WHERE household_visibility IS NOT NULL OR household_record_name IS NOT NULL;
    `);
  });
}

export async function getHousehold(db: Database): Promise<Household | null> {
  const row = await householdRow(db);
  if (!row) return null;
  const members = await db.getAllAsync<{ memberId: string; displayName: string; isHead: number; isActive: number }>(
    `SELECT member_id AS memberId, display_name AS displayName, is_head AS isHead, is_active AS isActive
     FROM household_members ORDER BY is_head DESC, display_name, member_id`,
  );
  const savedRatio = await loadSavedRatio(db);
  const activeIds = members.filter((m) => m.isActive).map((m) => m.memberId);
  return {
    name: row.name,
    myMemberId: row.my_member_id,
    isHead: Boolean(row.is_head),
    activatedAt: row.activated_at,
    members: members.map((m) => ({ ...m, isHead: Boolean(m.isHead), isActive: Boolean(m.isActive) })),
    savedRatio,
    ratio: effectiveRatio(savedRatio, activeIds),
  };
}

export async function listHouseholdEntries(db: Database, { month }: { month?: Month } = {}): Promise<HouseholdEntry[]> {
  const rows = await db.getAllAsync<EntryRow & { member_name: string | null }>(
    `SELECT e.*, m.display_name AS member_name
     FROM household_entries e LEFT JOIN household_members m ON m.member_id = e.member_id
     WHERE e.is_deleted = 0 ${month ? 'AND e.occurred_at >= ? AND e.occurred_at < ?' : ''}
     ORDER BY e.occurred_at DESC, e.record_name`,
    ...(month ? [month, shiftMonth(month, 1)] : []),
  );
  const me = (await householdRow(db))?.my_member_id;
  return rows.map((row) => ({ ...toEntry(row), memberName: row.member_name || 'Member', isMine: row.member_id === me }));
}

export type TransactionHouseholdState = { isVisible: boolean; entry: HouseholdEntry | null };

/** Null when there is no active household to show the transaction to. */
export async function transactionHouseholdState(
  db: Database,
  transactionId: number,
): Promise<TransactionHouseholdState | null> {
  const household = await householdRow(db);
  if (!household?.activated_at) return null;
  const row = await db.getFirstAsync<{
    visibility: 'visible' | 'hidden' | null;
    smsReceivedAt: string | null;
    recordName: string | null;
  }>(
    `SELECT t.household_visibility AS visibility, s.received_at AS smsReceivedAt, t.household_record_name AS recordName
     FROM transactions t LEFT JOIN sms_messages s ON s.id = t.sms_id WHERE t.id = ?`,
    transactionId,
  );
  if (!row) return null;
  const entries = row.recordName ? await listEntriesByName(db, row.recordName) : [];
  return {
    isVisible: isVisibleToHousehold(row.visibility, row.smsReceivedAt, household.activated_at),
    entry: entries[0] ?? null,
  };
}

export async function setHouseholdVisibility(db: Database, transactionId: number, isVisible: boolean): Promise<void> {
  await writeTransaction(db, async () => {
    await db.runAsync(
      'UPDATE transactions SET household_visibility = ? WHERE id = ?',
      isVisible ? 'visible' : 'hidden',
      transactionId,
    );
    await applyReconcilePlan(db, await planReconcileFromDatabase(db));
  });
}

export async function setShared(db: Database, transactionId: number, isShared: boolean): Promise<void> {
  await writeTransaction(db, async () => {
    await applyReconcilePlan(db, await planReconcileFromDatabase(db));
    const household = await getHousehold(db);
    const row = await db.getFirstAsync<EntryRow & { is_lent: number }>(
      `SELECT e.*, EXISTS (SELECT 1 FROM lendings WHERE transaction_id = t.id) AS is_lent
       FROM transactions t JOIN household_entries e ON e.record_name = t.household_record_name
       WHERE t.id = ? AND e.is_deleted = 0`,
      transactionId,
    );
    if (!household || !row) throw new Error('Make this visible to the household before sharing it.');
    if (isShared && row.is_lent) throw new Error('Money you lent can’t also be a shared expense.');
    const split: Split | null = isShared
      ? { ratio: household.ratio, shares: splitAmount(row.amount_minor, household.ratio), paid: [] }
      : null;
    await db.runAsync(
      `UPDATE household_entries SET split_json = ?, local_revision = local_revision + 1 WHERE record_name = ?`,
      split && JSON.stringify(split),
      row.record_name,
    );
  });
}

/** Only the payer marks a share paid, so only your own entries change. */
export async function setSharePaid(db: Database, recordName: string, memberId: string, isPaid: boolean): Promise<void> {
  await writeTransaction(db, async () => {
    const row = await db.getFirstAsync<EntryRow>(
      'SELECT * FROM household_entries WHERE record_name = ? AND is_local = 1 AND is_deleted = 0',
      recordName,
    );
    const split = row && parseSplit(row.split_json);
    if (!split) throw new Error('That shared expense no longer exists.');
    const paid = split.paid.filter((id) => id !== memberId);
    if (isPaid) paid.push(memberId);
    await db.runAsync(
      `UPDATE household_entries SET split_json = ?, local_revision = local_revision + 1 WHERE record_name = ?`,
      JSON.stringify({ ...split, paid: paid.sort() }),
      recordName,
    );
  });
}

export async function saveRatio(db: Database, ratio: Ratio): Promise<void> {
  await writeTransaction(db, async () => {
    const household = await getHousehold(db);
    if (!household?.isHead) throw new Error('Only the head of the household can change the split.');
    const activeIds = household.members.filter((m) => m.isActive).map((m) => m.memberId);
    if (!isCompleteRatio(ratio, activeIds)) throw new Error('The split has to cover everyone and add up to 100%.');
    await replaceRatio(db, ratio);
    await db.runAsync('UPDATE household SET settings_revision = settings_revision + 1');
  });
}

export async function setMyDisplayName(db: Database, displayName: string): Promise<void> {
  const name = displayName.trim();
  if (!name) throw new Error('Enter a name.');
  await writeTransaction(db, async () => {
    await db.runAsync(
      `UPDATE household_members SET display_name = ?, local_revision = local_revision + 1
       WHERE member_id = (SELECT my_member_id FROM household)`,
      name,
    );
  });
}

// Reconciling turns your transactions into household entries. It only writes when something changed,
// so it can run after every write without feeding itself.
export async function reconcileHousehold(db: Database, newRecordName = randomRecordName): Promise<boolean> {
  if (isEmptyPlan(await planReconcileFromDatabase(db))) return false;
  await writeTransaction(db, async () => {
    await applyReconcilePlan(db, await planReconcileFromDatabase(db), newRecordName);
  });
  return true;
}

type ReconcilePlan = {
  create: { transactionId: number; projection: EntryProjection }[];
  update: { recordName: string; projection: EntryProjection; split: Split | null }[];
  unlink: { transactionId: number; recordName: string }[];
  tombstone: string[];
};

function planReconcile(
  activatedAt: string | null,
  candidates: readonly HouseholdCandidate[],
  localEntries: readonly EntryRow[],
): ReconcilePlan {
  const plan: ReconcilePlan = { create: [], update: [], unlink: [], tombstone: [] };
  const liveEntries = new Map(localEntries.filter((e) => !e.is_deleted).map((e) => [e.record_name, e]));
  const linked = new Set<string>();

  for (const transaction of candidates) {
    const entry = transaction.householdRecordName ? liveEntries.get(transaction.householdRecordName) : undefined;
    const isEligible =
      activatedAt !== null &&
      !transaction.isSelfTransfer &&
      isVisibleToHousehold(transaction.householdVisibility, transaction.smsReceivedAt, activatedAt);

    if (!isEligible) {
      if (transaction.householdRecordName) {
        plan.unlink.push({ transactionId: transaction.id, recordName: transaction.householdRecordName });
      }
      continue;
    }
    const projection = projectEntry(transaction);
    if (!entry) {
      plan.create.push({ transactionId: transaction.id, projection });
      continue;
    }
    linked.add(entry.record_name);
    const current = toEntry(entry);
    const split = adjustSplit(current.split, transaction);
    if (!sameProjection(current, projection) || JSON.stringify(split) !== JSON.stringify(current.split)) {
      plan.update.push({ recordName: entry.record_name, projection, split });
    }
  }
  for (const recordName of liveEntries.keys()) if (!linked.has(recordName)) plan.tombstone.push(recordName);
  return plan;
}

export async function collectOutgoing(db: Database): Promise<OutgoingRecord[]> {
  const household = await householdRow(db);
  if (!household) return [];
  const entries = await db.getAllAsync<EntryRow>(
    'SELECT * FROM household_entries WHERE is_local = 1 AND local_revision > pushed_revision ORDER BY occurred_at, record_name',
  );
  const outgoing: OutgoingRecord[] = entries.map((row) => ({
    recordType: 'Entry',
    recordName: row.record_name,
    revision: row.local_revision,
    payload: row.is_deleted ? null : JSON.stringify(entryPayload(row)),
  }));

  const me = await db.getFirstAsync<{ displayName: string; revision: number }>(
    `SELECT display_name AS displayName, local_revision AS revision FROM household_members
     WHERE member_id = ? AND local_revision > pushed_revision`,
    household.my_member_id,
  );
  if (me) {
    outgoing.push({
      recordType: 'Member',
      recordName: memberRecordName(household.my_member_id),
      revision: me.revision,
      payload: JSON.stringify({ v: PAYLOAD_VERSION, memberId: household.my_member_id, displayName: me.displayName }),
    });
  }
  if (household.is_head && household.settings_revision > household.settings_pushed_revision) {
    outgoing.push({
      recordType: 'Settings',
      recordName: SETTINGS_RECORD_NAME,
      revision: household.settings_revision,
      payload: JSON.stringify({ v: PAYLOAD_VERSION, name: household.name, ratio: await loadSavedRatio(db) }),
    });
  }
  return outgoing;
}

/** Called once the native outbox holds these records, which it then delivers on its own. */
export async function markHandedOff(db: Database, records: readonly OutgoingRecord[]): Promise<void> {
  if (records.length === 0) return;
  await writeTransaction(db, async () => {
    for (const record of records) {
      if (record.recordType === 'Entry') {
        await db.runAsync(
          'UPDATE household_entries SET pushed_revision = MAX(pushed_revision, ?) WHERE record_name = ?',
          record.revision,
          record.recordName,
        );
      } else if (record.recordType === 'Member') {
        await db.runAsync(
          `UPDATE household_members SET pushed_revision = MAX(pushed_revision, ?)
           WHERE member_id = (SELECT my_member_id FROM household)`,
          record.revision,
        );
      } else {
        await db.runAsync(
          'UPDATE household SET settings_pushed_revision = MAX(settings_pushed_revision, ?)',
          record.revision,
        );
      }
    }
    await db.runAsync('DELETE FROM household_entries WHERE is_deleted = 1 AND pushed_revision >= local_revision');
  });
}

export async function applyInbound(db: Database, changes: readonly InboundChange[], now = new Date()): Promise<void> {
  if (changes.length === 0) return;
  await writeTransaction(db, async () => {
    const household = await householdRow(db);
    if (!household) return;
    for (const change of changes) {
      if (change.type === 'roster') await applyRoster(db, change.members);
      else if (change.recordType === 'Entry') await applyEntry(db, change.recordName, change.payload);
      else if (change.recordType === 'Member') await applyMember(db, household.my_member_id, change.payload);
      else await applySettings(db, change.payload);
    }
    await activateIfReady(db, now);
  });
}

async function applyEntry(db: Database, recordName: string, payload: string | null): Promise<void> {
  const existing = await db.getFirstAsync<{ isLocal: number }>(
    'SELECT is_local AS isLocal FROM household_entries WHERE record_name = ?',
    recordName,
  );
  // This phone wrote it, so its own copy is newer than anything coming back.
  if (existing?.isLocal) return;
  if (payload === null) {
    await db.runAsync('DELETE FROM household_entries WHERE record_name = ?', recordName);
    return;
  }
  const entry = parseEntryPayload(payload);
  await db.runAsync(
    `INSERT INTO household_entries (
       record_name, member_id, is_local, occurred_at, kind, currency, amount_minor, title, category,
       split_json, lent_repaid_minor
     ) VALUES (?, ?, 0, ?, ?, ?, ?, ?, ?, ?, ?)
     ON CONFLICT (record_name) DO UPDATE SET
       member_id = excluded.member_id, occurred_at = excluded.occurred_at, kind = excluded.kind,
       currency = excluded.currency, amount_minor = excluded.amount_minor, title = excluded.title,
       category = excluded.category, split_json = excluded.split_json, lent_repaid_minor = excluded.lent_repaid_minor`,
    recordName,
    entry.memberId,
    entry.occurredAt,
    entry.kind,
    entry.currency,
    entry.amountMinor,
    entry.title,
    entry.category,
    entry.split && JSON.stringify(entry.split),
    entry.lentRepaidMinor,
  );
}

async function applyMember(db: Database, myMemberId: string, payload: string | null): Promise<void> {
  if (payload === null) return;
  const member = parsePayload(payload, (value) => isString(value.memberId) && isString(value.displayName));
  await db.runAsync(
    `INSERT INTO household_members (member_id, display_name) VALUES (?, ?)
     ON CONFLICT (member_id) DO UPDATE SET display_name = excluded.display_name
       WHERE member_id <> ? OR local_revision <= pushed_revision`,
    member.memberId as string,
    member.displayName as string,
    myMemberId,
  );
}

async function applySettings(db: Database, payload: string | null): Promise<void> {
  if (payload === null) return;
  const household = await householdRow(db);
  if (household?.is_head && household.settings_revision > household.settings_pushed_revision) return;
  const settings = parsePayload(payload, (value) => isString(value.name) && isIntegerRecord(value.ratio));
  await db.runAsync('UPDATE household SET name = ?', settings.name as string);
  await replaceRatio(db, settings.ratio as Ratio);
}

async function applyRoster(db: Database, members: readonly RosterMember[]): Promise<void> {
  await db.runAsync('UPDATE household_members SET is_active = 0');
  for (const member of members) {
    await db.runAsync(
      `INSERT INTO household_members (member_id, display_name, is_head, is_active) VALUES (?, '', ?, ?)
       ON CONFLICT (member_id) DO UPDATE SET is_head = excluded.is_head, is_active = excluded.is_active`,
      member.memberId,
      member.isHead ? 1 : 0,
      member.isActive ? 1 : 0,
    );
  }
  // You're always in your own household, whatever an older share record says.
  await db.runAsync('UPDATE household_members SET is_active = 1 WHERE member_id = (SELECT my_member_id FROM household)');
}

// From the moment a second person joins, new transactions are visible; everything before stays private.
async function activateIfReady(db: Database, now: Date): Promise<void> {
  const household = await householdRow(db);
  if (!household || household.activated_at) return;
  const active = await db.getFirstAsync<{ count: number }>(
    'SELECT COUNT(*) AS count FROM household_members WHERE is_active = 1',
  );
  if ((active?.count ?? 0) < 2) return;
  await db.runAsync('UPDATE household SET activated_at = ?', now.toISOString());
  await db.runAsync("UPDATE transactions SET household_visibility = 'hidden' WHERE household_visibility IS NULL");
}

async function planReconcileFromDatabase(db: Database): Promise<ReconcilePlan> {
  const household = await householdRow(db);
  if (!household) return { create: [], update: [], unlink: [], tombstone: [] };
  const [candidates, localEntries] = await Promise.all([
    listHouseholdCandidates(db),
    db.getAllAsync<EntryRow>('SELECT * FROM household_entries WHERE is_local = 1'),
  ]);
  return planReconcile(household.activated_at, candidates, localEntries);
}

async function applyReconcilePlan(
  db: Database,
  plan: ReconcilePlan,
  newRecordName: () => string = randomRecordName,
): Promise<void> {
  if (isEmptyPlan(plan)) return;
  const household = await householdRow(db);
  if (!household) return;
  for (const { transactionId, recordName } of plan.unlink) {
    await db.runAsync('UPDATE transactions SET household_record_name = NULL WHERE id = ?', transactionId);
    if (!plan.tombstone.includes(recordName)) plan.tombstone.push(recordName);
  }
  for (const recordName of plan.tombstone) {
    await db.runAsync(
      'DELETE FROM household_entries WHERE record_name = ? AND is_local = 1 AND pushed_revision = 0',
      recordName,
    );
    await db.runAsync(
      `UPDATE household_entries SET is_deleted = 1, split_json = NULL, local_revision = local_revision + 1
       WHERE record_name = ? AND is_local = 1 AND is_deleted = 0`,
      recordName,
    );
  }
  for (const { transactionId, projection } of plan.create) {
    const recordName = newRecordName();
    await db.runAsync(
      `INSERT INTO household_entries (
         record_name, member_id, is_local, occurred_at, kind, currency, amount_minor, title, category,
         lent_repaid_minor, local_revision
       ) VALUES (?, ?, 1, ?, ?, ?, ?, ?, ?, ?, 1)`,
      recordName,
      household.my_member_id,
      projection.occurredAt,
      projection.kind,
      projection.currency,
      projection.amountMinor,
      projection.title,
      projection.category,
      projection.lentRepaidMinor,
    );
    await db.runAsync('UPDATE transactions SET household_record_name = ? WHERE id = ?', recordName, transactionId);
  }
  for (const { recordName, projection, split } of plan.update) {
    await db.runAsync(
      `UPDATE household_entries
       SET occurred_at = ?, kind = ?, currency = ?, amount_minor = ?, title = ?, category = ?, lent_repaid_minor = ?,
           split_json = ?, local_revision = local_revision + 1
       WHERE record_name = ?`,
      projection.occurredAt,
      projection.kind,
      projection.currency,
      projection.amountMinor,
      projection.title,
      projection.category,
      projection.lentRepaidMinor,
      split && JSON.stringify(split),
      recordName,
    );
  }
}

function isEmptyPlan(plan: ReconcilePlan): boolean {
  return plan.create.length + plan.update.length + plan.unlink.length + plan.tombstone.length === 0;
}

function isVisibleToHousehold(
  visibility: 'visible' | 'hidden' | null,
  smsReceivedAt: string | null,
  activatedAt: string,
): boolean {
  if (visibility) return visibility === 'visible';
  return smsReceivedAt === null || smsReceivedAt >= activatedAt;
}

function projectEntry(transaction: StoredTransaction): EntryProjection {
  return {
    occurredAt: transaction.occurredAt,
    kind: transaction.kind,
    currency: transaction.currency,
    amountMinor: transaction.amountMinor,
    title: transaction.merchant,
    category: transaction.category,
    lentRepaidMinor: transaction.lending ? transaction.lending.repaidMinor : null,
  };
}

// A split keeps the ratio it was made with; only its shares follow a corrected amount.
function adjustSplit(split: Split | null, transaction: StoredTransaction): Split | null {
  if (!split || transaction.lending) return null;
  const sharedTotal = Object.values(split.shares).reduce((sum, share) => sum + share, 0);
  if (sharedTotal === transaction.amountMinor) return split;
  return { ...split, shares: splitAmount(transaction.amountMinor, split.ratio) };
}

function sameProjection(entry: EntryProjection, projection: EntryProjection): boolean {
  return (Object.keys(projection) as (keyof EntryProjection)[]).every((key) => entry[key] === projection[key]);
}

function toEntry(row: EntryRow): Omit<HouseholdEntry, 'memberName' | 'isMine'> {
  return {
    recordName: row.record_name,
    memberId: row.member_id,
    occurredAt: row.occurred_at,
    kind: row.kind,
    currency: row.currency,
    amountMinor: row.amount_minor,
    title: row.title,
    category: row.category,
    split: parseSplit(row.split_json),
    lentRepaidMinor: row.lent_repaid_minor,
  };
}

function entryPayload(row: EntryRow): EntryPayload {
  const { recordName: _recordName, ...entry } = toEntry(row);
  return { v: PAYLOAD_VERSION, ...entry };
}

function parseEntryPayload(payload: string): EntryPayload {
  const value = parsePayload(
    payload,
    (v) =>
      isString(v.memberId) &&
      isString(v.occurredAt) &&
      (v.kind === 'card' || v.kind === 'transfer' || v.kind === 'cash') &&
      isString(v.currency) &&
      Number.isInteger(v.amountMinor) &&
      isString(v.title) &&
      isString(v.category) &&
      (v.lentRepaidMinor === null || Number.isInteger(v.lentRepaidMinor)),
  );
  return { ...(value as EntryPayload), split: value.split == null ? null : parseSplit(JSON.stringify(value.split)) };
}

function parsePayload(payload: string, isValid: (value: Record<string, unknown>) => boolean): Record<string, unknown> {
  const value: unknown = JSON.parse(payload);
  if (typeof value !== 'object' || value === null) throw new Error('A household record isn’t readable.');
  const record = value as Record<string, unknown>;
  if (typeof record.v !== 'number' || record.v > PAYLOAD_VERSION) {
    throw new Error('Someone in your household has a newer version of Spentry. Update to keep syncing.');
  }
  if (!isValid(record)) throw new Error('A household record isn’t readable.');
  return record;
}

function isString(value: unknown): value is string {
  return typeof value === 'string';
}

function isIntegerRecord(value: unknown): value is Record<string, number> {
  return (
    typeof value === 'object' && value !== null && Object.values(value).every((n) => Number.isInteger(n))
  );
}

async function householdRow(db: Database): Promise<HouseholdRow | null> {
  return db.getFirstAsync<HouseholdRow>('SELECT * FROM household WHERE id = 1');
}

async function listEntriesByName(db: Database, recordName: string): Promise<HouseholdEntry[]> {
  const me = (await householdRow(db))?.my_member_id;
  const rows = await db.getAllAsync<EntryRow & { member_name: string | null }>(
    `SELECT e.*, m.display_name AS member_name
     FROM household_entries e LEFT JOIN household_members m ON m.member_id = e.member_id
     WHERE e.record_name = ? AND e.is_deleted = 0`,
    recordName,
  );
  return rows.map((row) => ({ ...toEntry(row), memberName: row.member_name || 'Member', isMine: row.member_id === me }));
}

async function loadSavedRatio(db: Database): Promise<Ratio> {
  const rows = await db.getAllAsync<{ memberId: string; basisPoints: number }>(
    'SELECT member_id AS memberId, basis_points AS basisPoints FROM household_ratios ORDER BY member_id',
  );
  return Object.fromEntries(rows.map((r) => [r.memberId, r.basisPoints]));
}

async function replaceRatio(db: Database, ratio: Ratio): Promise<void> {
  await db.runAsync('DELETE FROM household_ratios');
  for (const [memberId, basisPoints] of Object.entries(ratio)) {
    await db.runAsync('INSERT INTO household_ratios (member_id, basis_points) VALUES (?, ?)', memberId, basisPoints);
  }
}

function memberRecordName(memberId: string): string {
  return `Member-${memberId}`;
}

function randomRecordName(): string {
  const random = Array.from({ length: 4 }, () => Math.floor(Math.random() * 0x1_0000_0000).toString(16).padStart(8, '0'));
  return `Entry-${random.join('')}`;
}
