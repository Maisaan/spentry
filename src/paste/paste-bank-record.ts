import * as Clipboard from 'expo-clipboard';
import { router } from 'expo-router';
import { Alert } from 'react-native';

import { recognizeText } from '@/modules/text-recognition';
import type { Database } from '@/db/database';
import { findTransferLikeSlip, logPastedSms, type PastedSmsOutcome, type StoredTransfer } from '@/db/sms-store';
import { describeError } from '@/describe-error';
import { isAppLocked } from '@/lock/app-lock';
import { parseTransferSlip, type TransferSlip } from '@/slips/parse-transfer-slip';
import { encodeSlipParam } from '@/slips/slip-param';
import { fullDateTime } from '@/transactions/calendar';
import { formatAmount } from '@/transactions/money';

/**
 * Logs a copied bank SMS, or opens a copied transfer slip image for review before logging it.
 * Shows nothing if the app locked meanwhile: alerts and sheets would open above the lock screen.
 */
export async function pasteBankRecord(db: Database): Promise<void> {
  try {
    if (await Clipboard.hasImageAsync()) return await reviewPastedSlip(db);
    if (await Clipboard.hasStringAsync()) return await logPastedText(db);
    Alert.alert('Nothing to paste', 'Copy a bank SMS or a transfer slip image first.');
  } catch (error) {
    showPasteError(error);
  }
}

function showPasteError(error: unknown) {
  if (!isAppLocked()) Alert.alert('Couldn’t paste', describeError(error));
}

// iOS hands over an empty clipboard when you tap Don't Allow on its paste prompt.
async function logPastedText(db: Database): Promise<void> {
  const text = await Clipboard.getStringAsync();
  if (text.trim() === '') return;
  const outcome = await logPastedSms(db, text, new Date());
  if (!isAppLocked()) showPastedSmsOutcome(outcome);
}

async function reviewPastedSlip(db: Database): Promise<void> {
  const image = await Clipboard.getImageAsync({ format: 'jpeg' });
  if (!image) return;

  const slip = parseTransferSlip(await recognizeText(image.data));
  if (isAppLocked()) return;
  if (!slip) return Alert.alert('Not a transfer slip', 'Copy a BML or MIB transfer slip, or a bank SMS.');
  if (!slip.isSuccessful) return Alert.alert('Transfer didn’t go through', 'This slip doesn’t show a successful transfer.');
  if (slip.isIncoming) {
    return Alert.alert(
      'Money coming in?',
      'This slip reads as a transfer to you, which isn’t spending. If it went out and the minus sign was missed, add it anyway.',
      [
        { text: 'Cancel', style: 'cancel' },
        { text: 'Add Anyway', onPress: () => offerReview(db, slip).catch(showPasteError) },
      ],
    );
  }
  await offerReview(db, slip);
}

async function offerReview(db: Database, slip: TransferSlip): Promise<void> {
  const openReview = () => router.push({ pathname: '/add', params: { slip: encodeSlipParam(slip) } });
  const logged = await findTransferLikeSlip(db, slip);
  if (isAppLocked()) return;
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
