import { StyleSheet, Text, View } from 'react-native';

import { colors } from '@/constants/colors';
import type { StoredTransaction } from '@/db/sms-store';

const amountFormat = new Intl.NumberFormat('en', {
  minimumFractionDigits: 2,
  maximumFractionDigits: 2,
});

export function TransactionRow({ transaction }: { transaction: StoredTransaction }) {
  const { merchant, currency, amountMinor, bank, cardLast4, occurredAt } = transaction;
  const localDate = occurredAt.slice(0, 10);
  const localTime = occurredAt.slice(11, 16);

  return (
    <View style={styles.row}>
      <View style={styles.details}>
        <Text style={styles.merchant} numberOfLines={1}>
          {merchant}
        </Text>
        <Text style={styles.meta}>
          {bank} ••{cardLast4} · {localDate} {localTime}
        </Text>
      </View>
      <Text style={styles.amount}>
        {currency} {amountFormat.format(amountMinor / 100)}
      </Text>
    </View>
  );
}

const styles = StyleSheet.create({
  row: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 12,
    paddingHorizontal: 16,
    paddingVertical: 12,
    borderBottomWidth: StyleSheet.hairlineWidth,
    borderBottomColor: colors.separator,
  },
  details: { flex: 1, gap: 2 },
  merchant: { fontSize: 16, fontWeight: '600', color: colors.label },
  meta: { fontSize: 13, color: colors.secondaryLabel },
  amount: { fontSize: 16, fontVariant: ['tabular-nums'], color: colors.label },
});
