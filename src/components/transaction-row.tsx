import { router } from 'expo-router';
import { Pressable, StyleSheet, Text, View } from 'react-native';

import { colors } from '@/constants/colors';
import type { StoredTransaction } from '@/db/sms-store';
import { formatMoney } from '@/transactions/money';

import { MerchantInitial } from './merchant-initial';

export function TransactionRow({ transaction }: { transaction: StoredTransaction }) {
  const { id, merchant, bank, occurredAt } = transaction;
  const meta = `${transaction.kind === 'transfer' ? `${bank} transfer` : bank} · ${occurredAt.slice(11, 16)}`;

  return (
    <Pressable
      onPress={() => router.push({ pathname: '/transaction/[id]', params: { id } })}
      accessibilityRole="button"
      accessibilityLabel={`${merchant}, ${formatMoney(transaction)}, ${meta}`}
      style={({ pressed }) => [styles.row, pressed && styles.pressed]}>
      <MerchantInitial merchant={merchant} />
      <View style={styles.details}>
        <Text style={styles.merchant} numberOfLines={1}>
          {merchant}
        </Text>
        <Text style={styles.meta}>{meta}</Text>
      </View>
      <Text style={styles.amount}>{formatMoney(transaction)}</Text>
    </Pressable>
  );
}

const styles = StyleSheet.create({
  row: { flexDirection: 'row', alignItems: 'center', gap: 12, paddingHorizontal: 20, height: 60 },
  pressed: { backgroundColor: colors.fill },
  details: { flex: 1, gap: 1 },
  merchant: { fontSize: 16, fontWeight: '500', color: colors.label },
  meta: { fontSize: 13, color: colors.secondaryLabel },
  amount: { fontSize: 16, fontWeight: '500', fontVariant: ['tabular-nums'], color: colors.label },
});
