import { DatePicker, Host } from '@expo/ui/swift-ui';
import { router, useLocalSearchParams } from 'expo-router';
import { useSQLiteContext } from 'expo-sqlite';
import { useCallback, useState, useTransition } from 'react';
import { Alert, StyleSheet, Text, TextInput, View } from 'react-native';

import { GlassButton } from '@/components/glass-button';
import { colors } from '@/constants/colors';
import type { Database } from '@/db/database';
import { addRepayment } from '@/db/lending-store';
import { getTransactionDetail, type Lending, type TransactionDetail } from '@/db/sms-store';
import { useDatabaseQuery } from '@/db/use-database-query';
import { describeError } from '@/describe-error';
import { formatAmount, formatMoney } from '@/transactions/money';
import { parseAmount } from '@/transactions/transfer-reply';

export default function AddRepaymentScreen() {
  const { lendingId } = useLocalSearchParams<'/add-repayment'>();
  const loadLending = useCallback((db: Database) => getTransactionDetail(db, Number(lendingId)), [lendingId]);
  const lending = useDatabaseQuery(loadLending);

  if (lending.status === 'loading') return null;
  if (lending.status === 'error') return <Text style={styles.message}>{lending.message}</Text>;
  if (!lending.data?.lending) return <Text style={styles.message}>This is no longer marked as lent.</Text>;
  return <RepaymentForm transaction={lending.data} lending={lending.data.lending} />;
}

function RepaymentForm({ transaction, lending }: { transaction: TransactionDetail; lending: Lending }) {
  const db = useSQLiteContext();
  const [amountText, setAmountText] = useState(() => formatAmount(lending.owedMinor));
  const [repaidAt, setRepaidAt] = useState(() => new Date());
  const amount = parseAmount(amountText, transaction.currency);
  const isTooMuch = amount !== null && amount.amountMinor > lending.owedMinor;
  const [isSaving, startSaving] = useTransition();
  const canSave = amount !== null && !isTooMuch && !isSaving;
  const owed = formatMoney({ currency: transaction.currency, amountMinor: lending.owedMinor });

  const save = () => {
    if (!canSave) return;
    startSaving(async () => {
      try {
        await addRepayment(db, transaction.id, { amountMinor: amount.amountMinor, repaidAt });
        router.back();
      } catch (error) {
        Alert.alert('Couldn’t add the repayment', describeError(error));
      }
    });
  };

  return (
    <View style={styles.sheet}>
      <View style={styles.topBar}>
        <GlassButton label="Cancel" onPress={() => router.back()} />
        <Text style={styles.title}>Repayment</Text>
        <GlassButton label="Add" onPress={save} isDisabled={!canSave} prominent />
      </View>

      <View style={styles.group}>
        <View style={styles.field}>
          <Text style={styles.label}>From</Text>
          <Text style={styles.value} numberOfLines={1}>
            {transaction.merchant}
          </Text>
        </View>
        <View style={[styles.field, styles.divider]}>
          <Text style={styles.label}>Amount ({transaction.currency})</Text>
          <TextInput
            style={styles.input}
            value={amountText}
            onChangeText={setAmountText}
            placeholder="0.00"
            placeholderTextColor={colors.secondaryLabel}
            keyboardType="decimal-pad"
            selectTextOnFocus
            autoFocus
          />
        </View>
        <View style={[styles.field, styles.divider]}>
          <Text style={styles.label}>When</Text>
          <Host style={styles.datePicker} alignment="trailing">
            <DatePicker
              selection={repaidAt}
              displayedComponents={['date', 'hourAndMinute']}
              range={{ start: new Date(transaction.occurredAt), end: new Date() }}
              onDateChange={setRepaidAt}
            />
          </Host>
        </View>
      </View>
      <Text style={[styles.footnote, isTooMuch && styles.error]}>
        {owed} still owed. A repayment can’t be more than that.
      </Text>
    </View>
  );
}

const styles = StyleSheet.create({
  sheet: { paddingHorizontal: 20, paddingTop: 18, paddingBottom: 24 },
  message: { padding: 32, textAlign: 'center', fontSize: 15, color: colors.secondaryLabel },
  topBar: { flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center', minHeight: 32 },
  title: { fontSize: 17, fontWeight: '600', color: colors.label },
  group: { marginTop: 16, borderRadius: 12, backgroundColor: colors.groupedFill, paddingLeft: 14 },
  field: { flexDirection: 'row', alignItems: 'center', gap: 12, minHeight: 46, paddingRight: 14 },
  divider: { borderTopWidth: StyleSheet.hairlineWidth, borderTopColor: colors.separator },
  label: { fontSize: 16, color: colors.secondaryLabel },
  value: { flex: 1, fontSize: 16, color: colors.label, textAlign: 'right' },
  input: { flex: 1, fontSize: 16, color: colors.label, textAlign: 'right', paddingVertical: 12 },
  datePicker: { flex: 1, height: 46 },
  footnote: { fontSize: 13, lineHeight: 18, color: colors.secondaryLabel, marginTop: 8, marginHorizontal: 4 },
  error: { color: colors.destructive },
});
