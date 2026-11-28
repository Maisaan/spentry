import type { TransferReplies, TransferReplyEntry } from '@/modules/transfer-notifications';
import type { Database } from '@/db/database';
import { deleteUnrecognizedSms, findSmsIdByBody, logTransfer } from '@/db/sms-store';
import { parseTransferReply } from '@/transactions/transfer-reply';

import type { InboxDrainResult } from './drain-bank-sms-inbox';

/** Run after the SMS inbox is drained, so the SMS a reply answers is already stored. */
export async function drainTransferReplies(db: Database, replies: TransferReplies): Promise<InboxDrainResult> {
  const failures: unknown[] = [];

  for (const reply of await replies.entries()) {
    try {
      await applyTransferReply(db, reply);
      await replies.removeEntry(reply.id);
    } catch (error) {
      failures.push(error);
    }
  }

  return { failedCount: failures.length, firstError: failures[0] };
}

// A reply that can't be read is dropped: its SMS stays in Review, where the transfer can be logged by hand.
export async function applyTransferReply(db: Database, reply: TransferReplyEntry): Promise<void> {
  const smsId = await findSmsIdByBody(db, reply.smsMessage);
  if (smsId === null) return;

  if (reply.action === 'dismiss') {
    await deleteUnrecognizedSms(db, smsId);
    return;
  }
  const transfer = parseTransferReply(reply.text);
  if (transfer) await logTransfer(db, smsId, transfer);
}
