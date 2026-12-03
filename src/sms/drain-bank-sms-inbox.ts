import type { BankSmsInbox } from './bank-sms-inbox';

export type InboxDrainResult = {
  failedCount: number;
  firstError: unknown;
};

export async function drainBankSmsInbox(
  inbox: BankSmsInbox,
  ingest: (message: string, receivedAt: Date) => Promise<unknown>,
): Promise<InboxDrainResult> {
  const failures: unknown[] = [];

  for (const entry of await inbox.entries()) {
    try {
      if (entry.message.trim()) await ingest(entry.message, new Date(entry.receivedAt));
      await inbox.removeEntry(entry.id);
    } catch (error) {
      failures.push(error);
    }
  }

  return { failedCount: failures.length, firstError: failures[0] };
}
