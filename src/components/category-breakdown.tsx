import { router } from 'expo-router';
import Storage from 'expo-sqlite/kv-store';
import { SymbolView } from 'expo-symbols';
import { useState } from 'react';
import { Pressable, StyleSheet, Text, View } from 'react-native';

import { colors } from '@/constants/colors';
import type { Source, StoredTransaction } from '@/db/sms-store';
import type { Month } from '@/transactions/calendar';
import { categoryById } from '@/transactions/categories';
import { homeCurrencyTotalsByCategory, type CategoryTotal } from '@/transactions/category-totals';
import { formatRoundedAmount } from '@/transactions/money';

import { useCategoryColors } from './category-color';
import { CategoryIcon } from './category-icon';

const IS_OPEN_KEY = 'home.categoryBreakdownOpen';

type Props = { transactions: StoredTransaction[]; month: Month; source: Source | undefined };

export function CategoryBreakdown({ transactions, month, source }: Props) {
  const colorOf = useCategoryColors();
  const [isOpen, setIsOpen] = useState(() => Storage.getItemSync(IS_OPEN_KEY) === 'true');
  const totals = homeCurrencyTotalsByCategory(transactions);
  if (totals.length === 0) return null;

  const toggle = () => {
    Storage.setItemSync(IS_OPEN_KEY, String(!isOpen));
    setIsOpen(!isOpen);
  };

  return (
    <View style={styles.breakdown}>
      <Pressable
        onPress={toggle}
        accessibilityRole="button"
        accessibilityLabel="Spending by category"
        accessibilityState={{ expanded: isOpen }}
        style={styles.barToggle}>
        <View style={styles.bar}>
          {totals.map((total) => (
            <View key={total.category} style={{ flex: total.amountMinor, backgroundColor: colorOf(total.category) }} />
          ))}
        </View>
        <SymbolView name={isOpen ? 'chevron.up' : 'chevron.down'} size={12} weight="semibold" tintColor="gray" />
      </Pressable>
      {isOpen && (
        <View style={styles.group}>
          {totals.map((total, index) => (
            <CategoryRow
              key={total.category}
              total={total}
              largestMinor={totals[0].amountMinor}
              hasDivider={index > 0}
              onPress={() =>
                router.push({ pathname: '/category/[id]', params: { id: total.category, month, source: source ?? '' } })
              }
            />
          ))}
        </View>
      )}
    </View>
  );
}

function CategoryRow({
  total,
  largestMinor,
  hasDivider,
  onPress,
}: {
  total: CategoryTotal;
  largestMinor: number;
  hasDivider: boolean;
  onPress: () => void;
}) {
  const colorOf = useCategoryColors();
  const { label } = categoryById(total.category);
  const amount = formatRoundedAmount(total.amountMinor);

  return (
    <Pressable
      onPress={onPress}
      accessibilityRole="button"
      accessibilityLabel={`${label}, ${amount}`}
      style={({ pressed }) => [styles.row, pressed && styles.pressed]}>
      <CategoryIcon category={total.category} size={32} />
      <View style={[styles.rowBody, hasDivider && styles.divider]}>
        <View style={styles.rowText}>
          <Text style={styles.label}>{label}</Text>
          <Text style={styles.amount}>{amount}</Text>
        </View>
        <View style={styles.meter}>
          <View
            style={[
              styles.meterFill,
              { width: `${(total.amountMinor / largestMinor) * 100}%`, backgroundColor: colorOf(total.category) },
            ]}
          />
        </View>
      </View>
      <SymbolView name="chevron.right" size={12} weight="semibold" tintColor="gray" />
    </Pressable>
  );
}

const styles = StyleSheet.create({
  breakdown: { marginTop: 16, gap: 12 },
  barToggle: { flexDirection: 'row', alignItems: 'center', gap: 10, paddingVertical: 8, marginVertical: -8 },
  bar: { flex: 1, flexDirection: 'row', height: 10, borderRadius: 5, overflow: 'hidden', gap: 2 },
  group: { borderRadius: 12, borderCurve: 'continuous', overflow: 'hidden', backgroundColor: colors.groupedFill },
  row: { flexDirection: 'row', alignItems: 'center', gap: 12, paddingLeft: 12, paddingRight: 14 },
  pressed: { backgroundColor: colors.fill },
  rowBody: { flex: 1, gap: 6, paddingVertical: 11 },
  divider: { borderTopWidth: StyleSheet.hairlineWidth, borderTopColor: colors.separator },
  rowText: { flexDirection: 'row', justifyContent: 'space-between' },
  label: { fontSize: 16, color: colors.label },
  amount: { fontSize: 16, fontVariant: ['tabular-nums'], color: colors.label },
  meter: { height: 3, borderRadius: 2, backgroundColor: colors.fill },
  meterFill: { height: 3, borderRadius: 2 },
});
