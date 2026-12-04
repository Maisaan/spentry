import * as Clipboard from 'expo-clipboard';
import { router } from 'expo-router';
import { Alert } from 'react-native';

import { recognizeText } from '@/modules/text-recognition';
import type { Database } from '@/db/database';
import { findTransferLikeSlip, logPastedSms, type PastedSmsOutcome, type StoredTransfer } from '@/db/sms-store';
import { describeError } from '@/describe-error';
import { parseTransferSlip } from '@/slips/parse-transfer-slip';
import { encodeSlipParam } from '@/slips/slip-param';
import { fullDateTime } from '@/transactions/calendar';
import { formatAmount } from '@/transactions/money';

/** Logs a copied bank SMS, or opens a copied transfer slip image for review before logging it. */
export async function pasteBankRecord(db: Database): Promise<void> {
  try {
    if (await Clipboard.hasImageAsync()) return await reviewPastedSlip(db);
    if (await Clipboard.hasStringAsync()) return await logPastedText(db);
    Alert.alert('Nothing to paste', 'Copy a bank SMS or a transfer slip image first.');
  } catch (error) {
    Alert.alert('Couldn’t paste', describeError(error));
  }
}

// iOS hands over an empty clipboard when you tap Don't Allow on its paste prompt.
async function logPastedText(db: Database): Promise<void> {
  const text = await Clipboard.getStringAsync();
  if (text.trim() === '') return;
  showPastedSmsOutcome(await logPastedSms(db, text, new Date()));
}

async function reviewPastedSlip(db: Database): Promise<void> {
  const image = await Clipboard.getImageAsync({ format: 'jpeg' });
  if (!image) return;

  const slip = parseTransferSlip(await recognizeText(image.data));
  if (!slip) return Alert.alert('Not a transfer slip', 'Copy a BML or MIB transfer slip, or a bank SMS.');
  if (!slip.isSuccessful) return Alert.alert('Transfer didn’t go through', 'This slip doesn’t show a successful transfer.');
  if (slip.isIncoming) return Alert.alert('Money coming in', 'This slip is a transfer to you, so it isn’t spending.');

  const openReview = () => router.push({ pathname: '/add', params: { slip: encodeSlipParam(slip) } });
  const logged = await findTransferLikeSlip(db, slip);
  if (!logged) return openReview();
  Alert.alert('Already logged?', describeLoggedTransfer(logged), [
    { text: 'Cancel', style: 'cancel' },
    { text: 'Add Anyway', onPress: openReview },
  ]);
}

function describeLoggedTransfer({ bank, currency, amountMinor, merchant, occurredAt }: StoredTransfer): string {
  return `Spentry has a ${bank} transfer of ${currency} ${formatAmount(amountMinor)} to ${merchant} on ${fullDateTime(occurredAt)}.`;
}

function showPastedSmsOutcome(outcome: PastedSmsOutcome) {
  if (outcome === 'logged') return Alert.alert('Logged', 'It’s in your transactions now.');
  if (outcome === 'already-logged') return Alert.alert('Already logged', 'Spentry already has this SMS.');
  Alert.alert('Not a bank SMS Spentry reads', 'Copy the full text of a BML or MIB purchase or MIB transfer SMS, or a transfer slip image.');
}
