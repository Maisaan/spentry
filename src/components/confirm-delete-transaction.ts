import { Alert } from 'react-native';

import type { Database } from '@/db/database';
import { deleteTransaction, type StoredTransaction } from '@/db/sms-store';
import { describeError } from '@/describe-error';

export function confirmDeleteTransaction(
  db: Database,
  transaction: StoredTransaction,
  { onDeleted, onCancel }: { onDeleted?: () => void; onCancel?: () => void } = {},
) {
  const noun = transaction.kind === 'transfer' ? 'transfer' : 'purchase';
  const hasRepayments = Boolean(transaction.lending?.repaidMinor);
  const alsoDeleted =
    transaction.hasSms && hasRepayments
      ? 'Its SMS and repayments are'
      : transaction.hasSms
        ? 'Its SMS is'
        : hasRepayments
          ? 'Its repayments are'
          : null;
  const consequence = `${alsoDeleted ? `${alsoDeleted} deleted too. ` : ''}This can’t be undone.`;
  Alert.alert(`Delete this ${noun}?`, consequence, [
    { text: 'Cancel', style: 'cancel', onPress: onCancel },
    {
      text: 'Delete',
      style: 'destructive',
      onPress: () =>
        deleteTransaction(db, transaction.id)
          .then(onDeleted)
          .catch((error: unknown) => Alert.alert(`Couldn’t delete the ${noun}`, describeError(error))),
    },
  ]);
}
