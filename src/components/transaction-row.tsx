import { router } from 'expo-router';
import { useSQLiteContext } from 'expo-sqlite';
import { Pressable, StyleSheet, Text, View } from 'react-native';
import ReanimatedSwipeable from 'react-native-gesture-handler/ReanimatedSwipeable';

import { colors } from '@/constants/colors';
import { sourceOf, type StoredTransaction } from '@/db/sms-store';
import { formatAmount, formatMoney } from '@/transactions/money';

import { CategoryIcon } from './category-icon';
import { confirmDeleteTransaction } from './confirm-delete-transaction';

/** `detail` replaces the usual source and time line. */
export function TransactionRow({ transaction, detail }: { transaction: StoredTransaction; detail?: string }) {
  const db = useSQLiteContext();
  const { id, merchant, occurredAt, lending } = transaction;
  const source = transaction.kind === 'transfer' ? `${transaction.bank} transfer` : sourceOf(transaction);
  const meta = detail ?? `${source} · ${occurredAt.slice(11, 16)}`;
  const lendingStatus = lending && (lending.owedMinor > 0 ? `${formatAmount(lending.owedMinor)} owed` : 'Repaid');
  const status = transaction.isSelfTransfer ? 'Self transfer' : lendingStatus;

  return (
    <ReanimatedSwipeable
      friction={2}
      rightThreshold={40}
      overshootRight={false}
      renderRightActions={(_progress, _translation, swipeable) => (
        <Pressable
          onPress={() => confirmDeleteTransaction(db, transaction, { onCancel: swipeable.close })}
          accessibilityRole="button"
          style={styles.deleteAction}>
          <Text style={styles.deleteLabel}>Delete</Text>
        </Pressable>
      )}>
      <Pressable
        onPress={() => router.push({ pathname: '/transaction/[id]', params: { id } })}
        accessibilityRole="button"
        accessibilityLabel={[merchant, formatMoney(transaction), meta, status].filter(Boolean).join(', ')}
        accessibilityActions={[{ name: 'delete', label: 'Delete' }]}
        onAccessibilityAction={(event) =>
          event.nativeEvent.actionName === 'delete' && confirmDeleteTransaction(db, transaction)
        }
        style={({ pressed }) => [styles.row, pressed && styles.pressed]}>
        <CategoryIcon category={transaction.category} />
        <View style={styles.details}>
          <Text style={styles.merchant} numberOfLines={1}>
            {merchant}
          </Text>
          <Text style={styles.meta}>{meta}</Text>
        </View>
        <View style={styles.amountColumn}>
          <Text style={[styles.amount, transaction.isSelfTransfer && styles.notSpending]}>{formatMoney(transaction)}</Text>
          {transaction.isSelfTransfer && <Text style={styles.meta}>{status}</Text>}
          {lending && <Text style={[styles.meta, lending.owedMinor > 0 ? styles.owed : styles.repaid]}>{lendingStatus}</Text>}
        </View>
      </Pressable>
    </ReanimatedSwipeable>
  );
}

const styles = StyleSheet.create({
  row: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 12,
    paddingHorizontal: 20,
    height: 60,
    backgroundColor: colors.background,
  },
  pressed: { backgroundColor: colors.groupedFill },
  details: { flex: 1, gap: 1 },
  merchant: { fontSize: 16, fontWeight: '500', color: colors.label },
  meta: { fontSize: 13, color: colors.secondaryLabel },
  amountColumn: { alignItems: 'flex-end', gap: 1 },
  owed: { color: colors.warning },
  repaid: { color: colors.success },
  amount: { fontSize: 16, fontWeight: '500', fontVariant: ['tabular-nums'], color: colors.label },
  notSpending: { color: colors.secondaryLabel },
  deleteAction: { width: 88, alignItems: 'center', justifyContent: 'center', backgroundColor: colors.destructive },
  deleteLabel: { fontSize: 16, fontWeight: '600', color: 'white' },
});
