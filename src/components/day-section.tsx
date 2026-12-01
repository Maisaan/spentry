import { StyleSheet, Text, View } from 'react-native';

import { colors } from '@/constants/colors';
import { dayTitle } from '@/transactions/calendar';
import type { DaySection } from '@/transactions/day-sections';
import { formatMoney } from '@/transactions/money';

export function DaySectionHeader({ section, today }: { section: DaySection; today: string }) {
  return (
    <View style={styles.dayHeader}>
      <Text style={styles.dayTitle}>{dayTitle(section.date, today)}</Text>
      <Text style={styles.dayTitle}>{section.totals.map(formatMoney).join(' · ')}</Text>
    </View>
  );
}

export function RowSeparator() {
  return <View style={styles.separator} />;
}

const styles = StyleSheet.create({
  dayHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    paddingHorizontal: 20,
    paddingTop: 20,
    paddingBottom: 6,
    backgroundColor: colors.background,
  },
  dayTitle: { fontSize: 13, fontWeight: '600', fontVariant: ['tabular-nums'], color: colors.secondaryLabel },
  separator: { height: StyleSheet.hairlineWidth, marginLeft: 66, backgroundColor: colors.separator },
});
