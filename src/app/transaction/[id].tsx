import { router, useLocalSearchParams } from 'expo-router';
import { useSQLiteContext } from 'expo-sqlite';
import { useCallback } from 'react';
import { Alert, Pressable, StyleSheet, Text, View } from 'react-native';

import { MerchantInitial } from '@/components/merchant-initial';
import { colors } from '@/constants/colors';
import type { Database } from '@/db/database';
import { deleteTransaction, getTransactionDetail, type TransactionDetail } from '@/db/sms-store';
import { useDatabaseQuery } from '@/db/use-database-query';
import { describeError } from '@/describe-error';
import { fullDateTime } from '@/transactions/calendar';
import { formatAmount, HOME_CURRENCY } from '@/transactions/money';

export default function TransactionDetailScreen() {
  const { id } = useLocalSearchParams<'/transaction/[id]'>();
  const loadDetail = useCallback((db: Database) => getTransactionDetail(db, Number(id)), [id]);
  const detail = useDatabaseQuery(loadDetail);

  if (detail.status === 'loading') return null;
  if (detail.status === 'error') {
    return <Text style={[styles.message, styles.destructive]}>Couldn&apos;t load this: {detail.message}</Text>;
  }
  if (!detail.data) return <Text style={styles.message}>This was deleted.</Text>;
  return <Detail transaction={detail.data} />;
}

function Detail({ transaction }: { transaction: TransactionDetail }) {
  const db = useSQLiteContext();
  const { merchant, currency, amountMinor, smsBody } = transaction;
  const isTransfer = transaction.kind === 'transfer';
  const noun = isTransfer ? 'transfer' : 'purchase';

  const confirmDelete = () => {
    Alert.alert(`Delete this ${noun}?`, 'Its SMS is deleted too. This can’t be undone.', [
      { text: 'Cancel', style: 'cancel' },
      {
        text: 'Delete',
        style: 'destructive',
        onPress: () =>
          deleteTransaction(db, transaction.id)
            .then(() => router.back())
            .catch((error: unknown) => Alert.alert(`Couldn’t delete the ${noun}`, describeError(error))),
      },
    ]);
  };

  return (
    <View style={styles.sheet}>
      <View style={styles.hero}>
        <MerchantInitial merchant={merchant} size={56} />
        <Text style={styles.merchant} selectable>
          {merchant}
        </Text>
        <Text style={styles.amount}>
          <Text style={styles.currency}>{currency} </Text>
          {formatAmount(amountMinor)}
        </Text>
        <Text style={styles.when}>{fullDateTime(transaction.occurredAt)}</Text>
      </View>

      <View style={styles.group}>
        {detailFields(transaction).map(([label, value], index) => (
          <View key={label} style={[styles.field, index > 0 && styles.fieldDivider]}>
            <Text style={styles.fieldLabel}>{label}</Text>
            <Text style={styles.fieldValue} selectable>
              {value}
            </Text>
          </View>
        ))}
      </View>

      <Text style={styles.caption}>ORIGINAL SMS</Text>
      <Text style={styles.sms} selectable>
        {smsBody}
      </Text>

      {isTransfer && (
        <Text style={styles.note}>BML doesn&apos;t text transfer amounts, so the name and amount are yours.</Text>
      )}
      {currency !== HOME_CURRENCY && (
        <Text style={styles.note}>Charged in {currency}. Not converted to {HOME_CURRENCY}.</Text>
      )}

      <Pressable onPress={confirmDelete} accessibilityRole="button" style={styles.deleteButton}>
        <Text style={[styles.deleteLabel, styles.destructive]}>{isTransfer ? 'Delete Transfer' : 'Delete Purchase'}</Text>
      </Pressable>
    </View>
  );
}

function detailFields(transaction: TransactionDetail): [label: string, value: string][] {
  if (transaction.kind === 'transfer') {
    return [
      ['From', `${transaction.bank} account`],
      ['Type', 'Transfer'],
    ];
  }
  const { bank, cardLast4, merchantCountry, referenceNo, approvalCode } = transaction;
  const fields: [label: string, value: string][] = [['Card', `${bank} ••${cardLast4}`]];
  if (merchantCountry) fields.push(['Country', merchantCountry]);
  if (referenceNo) fields.push(['Reference', referenceNo]);
  fields.push(['Approval code', approvalCode]);
  return fields;
}

const styles = StyleSheet.create({
  sheet: { paddingHorizontal: 20, paddingTop: 28, paddingBottom: 12 },
  message: { padding: 32, textAlign: 'center', fontSize: 15, color: colors.secondaryLabel },
  hero: { alignItems: 'center', gap: 4, paddingBottom: 22 },
  merchant: { fontSize: 20, fontWeight: '600', color: colors.label, marginTop: 8, textAlign: 'center' },
  amount: { fontSize: 34, fontWeight: '600', letterSpacing: -0.6, fontVariant: ['tabular-nums'], color: colors.label },
  currency: { fontSize: 18, fontWeight: '500', letterSpacing: 0, color: colors.secondaryLabel },
  when: { fontSize: 15, color: colors.secondaryLabel },
  group: { borderRadius: 12, backgroundColor: colors.groupedFill, paddingLeft: 14 },
  field: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    gap: 12,
    paddingVertical: 12,
    paddingRight: 14,
  },
  fieldDivider: { borderTopWidth: StyleSheet.hairlineWidth, borderTopColor: colors.separator },
  fieldLabel: { fontSize: 16, color: colors.secondaryLabel },
  fieldValue: { fontSize: 16, color: colors.label, fontVariant: ['tabular-nums'], flexShrink: 1, textAlign: 'right' },
  caption: { fontSize: 13, fontWeight: '600', color: colors.secondaryLabel, marginTop: 22, marginBottom: 6, marginLeft: 4 },
  sms: {
    borderRadius: 12,
    padding: 14,
    overflow: 'hidden',
    backgroundColor: colors.groupedFill,
    fontFamily: 'Menlo',
    fontSize: 12.5,
    lineHeight: 18,
    color: colors.label,
  },
  note: { fontSize: 13, color: colors.secondaryLabel, marginTop: 10, marginLeft: 4 },
  deleteButton: { alignItems: 'center', paddingVertical: 14, marginTop: 14 },
  deleteLabel: { fontSize: 17, fontWeight: '500' },
  destructive: { color: colors.destructive },
});
