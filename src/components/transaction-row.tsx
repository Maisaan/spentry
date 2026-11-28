import { router } from 'expo-router';
import { useSQLiteContext } from 'expo-sqlite';
import { Alert, Pressable, StyleSheet, Text, View } from 'react-native';
import ReanimatedSwipeable from 'react-native-gesture-handler/ReanimatedSwipeable';

import { colors } from '@/constants/colors';
import { deleteTransaction, sourceOf, type StoredTransaction } from '@/db/sms-store';
import { describeError } from '@/describe-error';
import { formatMoney } from '@/transactions/money';

import { CategoryIcon } from './category-icon';

export function TransactionRow({ transaction }: { transaction: StoredTransaction }) {
  const db = useSQLiteContext();
  const { id, merchant, occurredAt } = transaction;
  const source = transaction.kind === 'transfer' ? `${transaction.bank} transfer` : sourceOf(transaction);
  const meta = `${source} · ${occurredAt.slice(11, 16)}`;

  const remove = () =>
    deleteTransaction(db, id).catch((error: unknown) => Alert.alert('Couldn’t delete it', describeError(error)));

  return (
    <ReanimatedSwipeable
      friction={2}
      rightThreshold={40}
      overshootRight={false}
      renderRightActions={() => (
        <Pressable onPress={remove} accessibilityRole="button" style={styles.deleteAction}>
          <Text style={styles.deleteLabel}>Delete</Text>
        </Pressable>
      )}>
      <Pressable
        onPress={() => router.push({ pathname: '/transaction/[id]', params: { id } })}
        accessibilityRole="button"
        accessibilityLabel={`${merchant}, ${formatMoney(transaction)}, ${meta}`}
        accessibilityActions={[{ name: 'delete', label: 'Delete' }]}
        onAccessibilityAction={(event) => event.nativeEvent.actionName === 'delete' && remove()}
        style={({ pressed }) => [styles.row, pressed && styles.pressed]}>
        <CategoryIcon category={transaction.category} />
        <View style={styles.details}>
          <Text style={styles.merchant} numberOfLines={1}>
            {merchant}
          </Text>
          <Text style={styles.meta}>{meta}</Text>
        </View>
        <Text style={styles.amount}>{formatMoney(transaction)}</Text>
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
  amount: { fontSize: 16, fontWeight: '500', fontVariant: ['tabular-nums'], color: colors.label },
  deleteAction: { width: 88, alignItems: 'center', justifyContent: 'center', backgroundColor: colors.destructive },
  deleteLabel: { fontSize: 16, fontWeight: '600', color: 'white' },
});
