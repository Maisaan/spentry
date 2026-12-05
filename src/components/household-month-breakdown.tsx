import { useCallback } from 'react';
import { StyleSheet, Text, View } from 'react-native';

import { colors } from '@/constants/colors';
import type { Database } from '@/db/database';
import { getHousehold, listHouseholdEntries } from '@/db/household-store';
import { useDatabaseQuery } from '@/db/use-database-query';
import { monthBreakdown } from '@/household/month-breakdown';
import { useConversionRates } from '@/settings/conversion-rates';
import type { Month } from '@/transactions/calendar';
import { formatAmount, HOME_CURRENCY } from '@/transactions/money';

/** Under the month total once tapped: what you paid against what was really yours. */
export function HouseholdMonthBreakdown({ month, paidMinor }: { month: Month; paidMinor: number }) {
  const rates = useConversionRates();
  const load = useCallback(
    async (db: Database) => {
      const household = await getHousehold(db);
      if (!household?.activatedAt) return null;
      const [monthEntries, allEntries] = await Promise.all([listHouseholdEntries(db, { month }), listHouseholdEntries(db)]);
      return { me: household.myMemberId, monthEntries, allEntries };
    },
    [month],
  );
  const query = useDatabaseQuery(load);
  if (query.status !== 'ready' || !query.data) return null;
  const { me, monthEntries, allEntries } = query.data;
  const breakdown = monthBreakdown(paidMinor, monthEntries, allEntries, me, rates);
  const rows: [label: string, amountMinor: number][] = [
    ['You paid', breakdown.paidMinor],
    ['Your share', breakdown.myShareMinor],
    ['Owed to you', breakdown.owedToMeMinor],
    ['You owe', breakdown.iOweMinor],
  ];

  return (
    <View style={styles.group}>
      {rows.map(([label, amountMinor], index) => (
        <View key={label} style={[styles.row, index > 0 && styles.divider]}>
          <Text style={styles.label}>{label}</Text>
          <Text style={styles.value}>
            {HOME_CURRENCY} {formatAmount(amountMinor)}
          </Text>
        </View>
      ))}
    </View>
  );
}

const styles = StyleSheet.create({
  group: { marginTop: 12, borderRadius: 12, backgroundColor: colors.groupedFill, paddingLeft: 14 },
  row: { flexDirection: 'row', alignItems: 'center', minHeight: 40, paddingRight: 14 },
  divider: { borderTopWidth: StyleSheet.hairlineWidth, borderTopColor: colors.separator },
  label: { flex: 1, fontSize: 15, color: colors.secondaryLabel },
  value: { fontSize: 15, color: colors.label, fontVariant: ['tabular-nums'] },
});
