import type { Database } from '@/db/database';
import {
  applyInbound,
  collectOutgoing,
  endHousehold,
  getHousehold,
  markHandedOff,
  reconcileHousehold,
  startHousehold,
  type InboundChange,
} from '@/db/household-store';
import type { CloudInboxEntry, HouseholdCloud } from '@/native/household-cloud';

type Cloud = Pick<HouseholdCloud, 'state' | 'enqueue' | 'inbox' | 'removeInboxEntries'>;

/** Turns transactions into entries and hands every changed record to the cloud's outbox. */
export async function pushHousehold(db: Database, cloud: Cloud): Promise<void> {
  await reconcileHousehold(db);
  const outgoing = await collectOutgoing(db);
  if (outgoing.length === 0) return;
  await cloud.enqueue(outgoing);
  await markHandedOff(db, outgoing);
}

/** Entries leave the inbox only once applied, so a crash in between replays them, which is harmless. */
export async function drainHouseholdInbox(db: Database, cloud: Cloud): Promise<void> {
  const entries = await cloud.inbox();
  if (entries.length === 0) return;
  const endedAt = entries.findIndex((entry) => entry.kind === 'ended');
  // What arrives while joining waits for this phone's household to exist.
  if (endedAt === -1 && !(await getHousehold(db))) return;
  const batch = endedAt === -1 ? entries : entries.slice(0, endedAt);

  await applyInbound(db, batch.filter(isChange).map(toInboundChange));
  if (endedAt !== -1) await endHousehold(db);
  await cloud.removeInboxEntries(entries.slice(0, endedAt === -1 ? entries.length : endedAt + 1).map((e) => e.id));
  if (endedAt !== -1) await drainHouseholdInbox(db, cloud);
}

/** Brings this phone's household in line with the cloud's, after a crash between the two or a lost account. */
export async function alignWithCloud(db: Database, cloud: Cloud): Promise<void> {
  const [cloudState, household] = await Promise.all([cloud.state(), getHousehold(db)]);
  if (!cloudState && household) await endHousehold(db);
  if (cloudState && (!household || household.myMemberId !== cloudState.myMemberId)) {
    if (household) await endHousehold(db);
    await startHousehold(db, {
      name: 'Household',
      myMemberId: cloudState.myMemberId,
      isHead: cloudState.role === 'owner',
      myDisplayName: '',
    });
  }
}

type ChangeEntry = Exclude<CloudInboxEntry, { kind: 'ended' }>;

function isChange(entry: CloudInboxEntry): entry is ChangeEntry {
  return entry.kind !== 'ended';
}

function toInboundChange(entry: ChangeEntry): InboundChange {
  if (entry.kind === 'roster') return { type: 'roster', members: entry.members };
  return { type: 'record', recordType: entry.recordType, recordName: entry.recordName, payload: entry.payload ?? null };
}
