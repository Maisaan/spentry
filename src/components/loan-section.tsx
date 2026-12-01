import { Host, Toggle } from '@expo/ui/swift-ui';
import { labelsHidden } from '@expo/ui/swift-ui/modifiers';
import { router } from 'expo-router';
import { useSQLiteContext } from 'expo-sqlite';
import { useCallback } from 'react';
import { Alert, Pressable, StyleSheet, Text, useColorScheme, View } from 'react-native';

import { colors, iconHex } from '@/constants/colors';
import type { Database } from '@/db/database';
import { deleteLoanReturn, listLoanReturns, markAsLoan, unmarkLoan, type LoanReturn } from '@/db/loan-store';
import type { TransactionDetail } from '@/db/sms-store';
import { useDatabaseQuery } from '@/db/use-database-query';
import { describeError } from '@/describe-error';
import { dayTitle, maldivesToday } from '@/transactions/calendar';
import { formatAmount } from '@/transactions/money';

import { IconsaxIcon } from './iconsax-icon';

export function LoanSwitchRow({ transaction }: { transaction: TransactionDetail }) {
  const db = useSQLiteContext();
  const isLoan = transaction.loan !== null;

  const fail = (error: unknown) => Alert.alert('Couldn’t change the loan', describeError(error));
  const toggle = (on: boolean) => {
    if (on) return markAsLoan(db, transaction.id).catch(fail);
    if (!transaction.loan?.returnedMinor) return unmarkLoan(db, transaction.id).catch(fail);
    Alert.alert('No longer a loan?', 'The returns logged against it are deleted too.', [
      { text: 'Cancel', style: 'cancel' },
      { text: 'Delete Returns', style: 'destructive', onPress: () => unmarkLoan(db, transaction.id).catch(fail) },
    ]);
  };

  return (
    <View style={[styles.field, styles.divider]}>
      <Text style={styles.label}>Loan</Text>
      <View style={styles.spacer} />
      <Host matchContents>
        <Toggle isOn={isLoan} onIsOnChange={toggle} label="Loan" modifiers={[labelsHidden()]} />
      </Host>
    </View>
  );
}

export function LoanReturns({ transaction }: { transaction: TransactionDetail }) {
  const loadReturns = useCallback((db: Database) => listLoanReturns(db, transaction.id), [transaction.id]);
  const returns = useDatabaseQuery(loadReturns);
  const scheme = useColorScheme() === 'dark' ? 'dark' : 'light';
  const { loan } = transaction;
  if (!loan) return null;

  const isRepaid = loan.owedMinor === 0;
  const progress = Math.min(1, loan.returnedMinor / transaction.amountMinor);
  const addReturn = () => router.push({ pathname: '/add-return', params: { loanId: transaction.id } });

  return (
    <>
      <Text style={styles.header}>Paid back</Text>
      <View style={styles.group}>
        <View style={styles.field}>
          <Text style={styles.label}>{isRepaid ? 'Repaid' : 'Still owed'}</Text>
          <Text style={[styles.value, isRepaid ? styles.repaid : styles.owed]}>
            {isRepaid ? formatAmount(transaction.amountMinor) : formatAmount(loan.owedMinor)}
          </Text>
        </View>
        <View style={styles.track} accessibilityElementsHidden>
          <View style={[styles.fill, { width: `${progress * 100}%` }]} />
        </View>
        {returns.status === 'ready' &&
          returns.data.map((loanReturn) => <ReturnRow key={loanReturn.id} loanReturn={loanReturn} />)}
        {returns.status === 'error' && <Text style={[styles.field, styles.divider, styles.owed]}>{returns.message}</Text>}
        {!isRepaid && (
          <Pressable
            onPress={addReturn}
            accessibilityRole="button"
            style={({ pressed }) => [styles.field, styles.divider, pressed && styles.pressed]}>
            <IconsaxIcon name="addCircle" size={20} color={iconHex.tint[scheme]} />
            <Text style={styles.link}>Add Return</Text>
          </Pressable>
        )}
      </View>
    </>
  );
}

function ReturnRow({ loanReturn }: { loanReturn: LoanReturn }) {
  const db = useSQLiteContext();
  const when = dayTitle(loanReturn.returnedAt.slice(0, 10), maldivesToday(new Date()));
  const amount = formatAmount(loanReturn.amountMinor);

  const confirmDelete = () =>
    Alert.alert(`Delete the ${amount} return?`, undefined, [
      { text: 'Cancel', style: 'cancel' },
      {
        text: 'Delete',
        style: 'destructive',
        onPress: () =>
          deleteLoanReturn(db, loanReturn.id).catch((error: unknown) =>
            Alert.alert('Couldn’t delete the return', describeError(error)),
          ),
      },
    ]);

  return (
    <Pressable
      onPress={confirmDelete}
      accessibilityRole="button"
      accessibilityLabel={`${amount} returned ${when}`}
      accessibilityHint="Deletes this return"
      style={({ pressed }) => [styles.field, styles.divider, pressed && styles.pressed]}>
      <Text style={styles.text}>{when}</Text>
      <Text style={styles.value}>{amount}</Text>
    </Pressable>
  );
}

const styles = StyleSheet.create({
  header: { fontSize: 13, color: colors.secondaryLabel, textTransform: 'uppercase', marginTop: 20, marginBottom: 6, marginLeft: 18 },
  group: { borderRadius: 12, backgroundColor: colors.groupedFill, paddingLeft: 14 },
  field: { flexDirection: 'row', alignItems: 'center', gap: 10, minHeight: 46, paddingRight: 14 },
  divider: { borderTopWidth: StyleSheet.hairlineWidth, borderTopColor: colors.separator },
  pressed: { opacity: 0.6 },
  spacer: { flex: 1 },
  label: { fontSize: 16, color: colors.secondaryLabel },
  text: { fontSize: 16, color: colors.label },
  link: { fontSize: 16, color: colors.tint },
  value: { flex: 1, fontSize: 16, color: colors.label, fontVariant: ['tabular-nums'], textAlign: 'right' },
  owed: { color: colors.warning },
  repaid: { color: colors.success },
  track: { height: 6, borderRadius: 3, backgroundColor: colors.fill, overflow: 'hidden', marginRight: 14, marginBottom: 12 },
  fill: { height: '100%', backgroundColor: colors.success },
});
