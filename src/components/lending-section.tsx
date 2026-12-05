import { router } from 'expo-router';
import { useSQLiteContext } from 'expo-sqlite';
import { useCallback } from 'react';
import { Alert, Pressable, StyleSheet, Text, useColorScheme, View } from 'react-native';

import { colors, iconHex } from '@/constants/colors';
import type { Database } from '@/db/database';
import { deleteRepayment, listRepayments, markAsLent, unmarkLent, type Repayment } from '@/db/lending-store';
import type { TransactionDetail } from '@/db/sms-store';
import { useDatabaseQuery } from '@/db/use-database-query';
import { describeError } from '@/describe-error';
import { dayTitle, maldivesToday } from '@/transactions/calendar';
import { formatAmount } from '@/transactions/money';

import { IconsaxIcon } from './iconsax-icon';
import { SwitchRow } from './native-switch';

export function LentSwitchRow({ transaction }: { transaction: TransactionDetail }) {
  const db = useSQLiteContext();
  const isLent = transaction.lending !== null;

  const fail = (error: unknown) => Alert.alert('Couldn’t change Lent', describeError(error));
  const toggle = (on: boolean) => {
    if (on) return markAsLent(db, transaction.id).catch(fail);
    if (!transaction.lending?.repaidMinor) return unmarkLent(db, transaction.id).catch(fail);
    Alert.alert('Turn off Lent?', 'The repayments logged against it are deleted too.', [
      { text: 'Cancel', style: 'cancel' },
      { text: 'Delete Repayments', style: 'destructive', onPress: () => unmarkLent(db, transaction.id).catch(fail) },
    ]);
  };

  return <SwitchRow label="Lent" value={isLent} onValueChange={toggle} />;
}

export function LendingRepayments({ transaction }: { transaction: TransactionDetail }) {
  const loadRepayments = useCallback((db: Database) => listRepayments(db, transaction.id), [transaction.id]);
  const repayments = useDatabaseQuery(loadRepayments);
  const scheme = useColorScheme() === 'dark' ? 'dark' : 'light';
  const { lending } = transaction;
  if (!lending) return null;

  const isRepaid = lending.owedMinor === 0;
  const progress = Math.min(1, lending.repaidMinor / transaction.amountMinor);
  const openAddRepayment = () => router.push({ pathname: '/add-repayment', params: { lendingId: transaction.id } });

  return (
    <>
      <Text style={styles.header}>Paid back</Text>
      <View style={styles.group}>
        <View style={styles.field}>
          <Text style={styles.label}>{isRepaid ? 'Repaid' : 'Still owed'}</Text>
          <Text style={[styles.value, isRepaid ? styles.repaid : styles.owed]}>
            {isRepaid ? formatAmount(transaction.amountMinor) : formatAmount(lending.owedMinor)}
          </Text>
        </View>
        <View style={styles.track} accessibilityElementsHidden>
          <View style={[styles.fill, { width: `${progress * 100}%` }]} />
        </View>
        {repayments.status === 'ready' &&
          repayments.data.map((repayment) => <RepaymentRow key={repayment.id} repayment={repayment} />)}
        {repayments.status === 'error' && <Text style={[styles.field, styles.divider, styles.owed]}>{repayments.message}</Text>}
        {!isRepaid && (
          <Pressable
            onPress={openAddRepayment}
            accessibilityRole="button"
            style={({ pressed }) => [styles.field, styles.divider, pressed && styles.pressed]}>
            <IconsaxIcon name="addCircle" size={20} color={iconHex.tint[scheme]} />
            <Text style={styles.link}>Add Repayment</Text>
          </Pressable>
        )}
      </View>
    </>
  );
}

function RepaymentRow({ repayment }: { repayment: Repayment }) {
  const db = useSQLiteContext();
  const when = dayTitle(repayment.repaidAt.slice(0, 10), maldivesToday(new Date()));
  const amount = formatAmount(repayment.amountMinor);

  const confirmDelete = () =>
    Alert.alert(`Delete the ${amount} repayment?`, undefined, [
      { text: 'Cancel', style: 'cancel' },
      {
        text: 'Delete',
        style: 'destructive',
        onPress: () =>
          deleteRepayment(db, repayment.id).catch((error: unknown) =>
            Alert.alert('Couldn’t delete the repayment', describeError(error)),
          ),
      },
    ]);

  return (
    <Pressable
      onPress={confirmDelete}
      accessibilityRole="button"
      accessibilityLabel={`${amount} repaid ${when}`}
      accessibilityHint="Deletes this repayment"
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
  label: { fontSize: 16, color: colors.secondaryLabel },
  text: { fontSize: 16, color: colors.label },
  link: { fontSize: 16, color: colors.tint },
  value: { flex: 1, fontSize: 16, color: colors.label, fontVariant: ['tabular-nums'], textAlign: 'right' },
  owed: { color: colors.warning },
  repaid: { color: colors.success },
  track: { height: 6, borderRadius: 3, backgroundColor: colors.fill, overflow: 'hidden', marginRight: 14, marginBottom: 12 },
  fill: { height: '100%', backgroundColor: colors.success },
});
