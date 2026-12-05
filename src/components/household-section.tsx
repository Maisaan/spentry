import { useSQLiteContext } from 'expo-sqlite';
import { useCallback } from 'react';
import { Alert, StyleSheet, Text, View } from 'react-native';

import { colors } from '@/constants/colors';
import type { Database } from '@/db/database';
import {
  getHousehold,
  setHouseholdVisibility,
  setShared,
  setSharePaid,
  transactionHouseholdState,
  type Household,
  type HouseholdEntry,
} from '@/db/household-store';
import type { TransactionDetail } from '@/db/sms-store';
import { useDatabaseQuery } from '@/db/use-database-query';
import { describeError } from '@/describe-error';
import { formatAmount } from '@/transactions/money';

import { NativeSwitch, SwitchRow } from './native-switch';

/** The household switches for one of your transactions, shown only while you're in an active household. */
export function HouseholdSection({ transaction }: { transaction: TransactionDetail }) {
  const db = useSQLiteContext();
  const load = useCallback(
    async (database: Database) => {
      const [household, state] = await Promise.all([
        getHousehold(database),
        transactionHouseholdState(database, transaction.id),
      ]);
      return household && state ? { household, state } : null;
    },
    [transaction.id],
  );
  const query = useDatabaseQuery(load);
  if (query.status !== 'ready' || !query.data || transaction.isSelfTransfer) return null;
  const { household, state } = query.data;
  const fail = (error: unknown) => Alert.alert('Couldn’t change it', describeError(error));
  const entry = state.entry;

  return (
    <>
      <Text style={styles.header}>{household.name}</Text>
      <View style={styles.group}>
        <View style={styles.field}>
          <Text style={styles.label}>Visible to household</Text>
          <NativeSwitch
            label="Visible to household"
            value={state.isVisible}
            onValueChange={(on) => setHouseholdVisibility(db, transaction.id, on).catch(fail)}
          />
        </View>
        {entry && !transaction.lending && (
          <SwitchRow
            label="Shared"
            value={entry.split !== null}
            onValueChange={(on) => setShared(db, transaction.id, on).catch(fail)}
          />
        )}
        {entry?.split && <ShareRows entry={entry} household={household} onError={fail} />}
      </View>
      <Text style={styles.footnote}>
        {entry?.split
          ? 'Split by the ratio set when you shared it. Turn on Paid once someone pays you back.'
          : state.isVisible
            ? 'Everyone in the household sees this as yours. Turn on Shared to split it.'
            : 'Only you can see this.'}
      </Text>
    </>
  );
}

function ShareRows({
  entry,
  household,
  onError,
}: {
  entry: HouseholdEntry;
  household: Household;
  onError: (error: unknown) => void;
}) {
  const db = useSQLiteContext();
  const split = entry.split!;
  const nameOf = (memberId: string) =>
    memberId === household.myMemberId
      ? 'You'
      : household.members.find((m) => m.memberId === memberId)?.displayName || 'Member';

  return Object.entries(split.shares).map(([memberId, share]) => {
    const isPayer = memberId === entry.memberId;
    const label = `${nameOf(memberId)} · ${formatAmount(share)}`;
    return (
      <View key={memberId} style={[styles.field, styles.divider]}>
        <Text style={styles.label}>{label}</Text>
        {isPayer ? (
          <Text style={styles.value}>Your share</Text>
        ) : (
          <View style={styles.paid}>
            <Text style={styles.value}>Paid</Text>
            <NativeSwitch
              label={`${nameOf(memberId)} paid`}
              value={split.paid.includes(memberId)}
              onValueChange={(on) => setSharePaid(db, entry.recordName, memberId, on).catch(onError)}
            />
          </View>
        )}
      </View>
    );
  });
}

const styles = StyleSheet.create({
  header: { fontSize: 13, fontWeight: '600', color: colors.secondaryLabel, marginTop: 20, marginBottom: 8, marginLeft: 4 },
  group: { borderRadius: 12, backgroundColor: colors.groupedFill, paddingLeft: 14 },
  field: { flexDirection: 'row', alignItems: 'center', gap: 10, minHeight: 46, paddingRight: 14 },
  divider: { borderTopWidth: StyleSheet.hairlineWidth, borderTopColor: colors.separator },
  label: { flex: 1, fontSize: 16, color: colors.secondaryLabel, fontVariant: ['tabular-nums'] },
  value: { fontSize: 15, color: colors.secondaryLabel },
  paid: { flexDirection: 'row', alignItems: 'center', gap: 8 },
  footnote: { fontSize: 13, lineHeight: 18, color: colors.secondaryLabel, marginTop: 8, marginHorizontal: 4 },
});
