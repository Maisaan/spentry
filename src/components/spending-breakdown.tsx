import { router } from 'expo-router';
import Storage from 'expo-sqlite/kv-store';
import { SymbolView } from 'expo-symbols';
import { useState } from 'react';
import { PlatformColor, Pressable, StyleSheet, Text, View } from 'react-native';

import { colors } from '@/constants/colors';
import type { Source } from '@/db/sms-store';
import type { Month } from '@/transactions/calendar';
import {
  formatAmount,
  formatRoundedAmount,
  HOME_CURRENCY,
  type ConversionRates,
  type ConvertedTotal,
} from '@/transactions/money';
import {
  homeCurrencyTotalsByGroup,
  spendingGroupById,
  type GroupTotal,
  type Spending,
  type SpendingGroupId,
} from '@/transactions/spending';

import { useCategoryColors } from './category-color';
import { CategoryIcon } from './category-icon';

// Key predates the currency rows; renaming it would reset everyone's saved open state.
const IS_OPEN_KEY = 'home.categoryBreakdownOpen';
const ICON_SIZE = 32;
const ROW_INSET = 16;
const ICON_GAP = 14;

type Props = {
  spending: Spending[];
  rates: ConversionRates;
  convertedTotals: ConvertedTotal[];
  month: Month;
  source: Source | undefined;
};

export function SpendingBreakdown({ spending, rates, convertedTotals, month, source }: Props) {
  const colorOf = useCategoryColors();
  const [isOpen, setIsOpen] = useState(() => Storage.getItemSync(IS_OPEN_KEY) === 'true');
  const totals = homeCurrencyTotalsByGroup(spending, rates);
  const hasConvertedSpending = convertedTotals.some((total) => total.currency !== HOME_CURRENCY);
  if (totals.length === 0) return null;

  const toggle = () => {
    Storage.setItemSync(IS_OPEN_KEY, String(!isOpen));
    setIsOpen(!isOpen);
  };

  const open = (group: SpendingGroupId) => {
    if (group === 'lending') router.push('/lending');
    else router.push({ pathname: '/category/[id]', params: { id: group, month, source: source ?? '' } });
  };

  return (
    <View style={styles.breakdown}>
      <Pressable
        onPress={toggle}
        accessibilityRole="button"
        accessibilityLabel="Spending breakdown"
        accessibilityState={{ expanded: isOpen }}
        style={styles.barToggle}>
        <View style={styles.bar}>
          {totals.map((total) => (
            <View key={total.group} style={{ flex: total.amountMinor, backgroundColor: colorOf(total.group) }} />
          ))}
        </View>
        <SymbolView name={isOpen ? 'chevron.up' : 'chevron.down'} size={12} weight="semibold" tintColor="gray" />
      </Pressable>
      {isOpen && hasConvertedSpending && (
        <View style={styles.group}>
          {convertedTotals.map((total, index) => (
            <CurrencyRow key={total.currency} total={total} hasDivider={index > 0} />
          ))}
        </View>
      )}
      {isOpen ? (
        <View style={styles.group}>
          {totals.map((total, index) => (
            <GroupRow
              key={total.group}
              total={total}
              largestMinor={totals[0].amountMinor}
              hasDivider={index > 0}
              onPress={() => open(total.group)}
            />
          ))}
        </View>
      ) : (
        <View style={styles.legend}>
          {totals.map((total) => (
            <View key={total.group} style={styles.legendItem}>
              <View style={[styles.legendSwatch, { backgroundColor: colorOf(total.group) }]} />
              <Text style={styles.legendLabel}>
                {spendingGroupById(total.group).label}{' '}
                <Text style={styles.legendAmount}>{formatRoundedAmount(total.amountMinor)}</Text>
              </Text>
            </View>
          ))}
        </View>
      )}
    </View>
  );
}

function CurrencyRow({ total, hasDivider }: { total: ConvertedTotal; hasDivider: boolean }) {
  const label =
    total.currency === HOME_CURRENCY ? `Spent in ${HOME_CURRENCY}` : `${total.currency} ${formatAmount(total.amountMinor)}`;
  const amount = formatAmount(total.homeAmountMinor);

  return (
    <View style={styles.currencyRow} accessible accessibilityLabel={`${label}, ${HOME_CURRENCY} ${amount}`}>
      {hasDivider && <View style={[styles.divider, styles.currencyDivider]} />}
      <Text style={styles.label}>{label}</Text>
      <Text style={styles.amount}>{amount}</Text>
    </View>
  );
}

function GroupRow({
  total,
  largestMinor,
  hasDivider,
  onPress,
}: {
  total: GroupTotal;
  largestMinor: number;
  hasDivider: boolean;
  onPress: () => void;
}) {
  const colorOf = useCategoryColors();
  const { label } = spendingGroupById(total.group);
  const amount = formatRoundedAmount(total.amountMinor);

  return (
    <Pressable
      onPress={onPress}
      accessibilityRole="button"
      accessibilityLabel={`${label}, ${amount}`}
      style={({ pressed }) => [styles.row, pressed && styles.pressed]}>
      {hasDivider && <View style={styles.divider} />}
      <CategoryIcon category={total.group} size={ICON_SIZE} />
      <View style={styles.rowBody}>
        <View style={styles.rowText}>
          <Text style={styles.label}>{label}</Text>
          <View style={styles.amountWithChevron}>
            <Text style={styles.amount}>{amount}</Text>
            <SymbolView name="chevron.right" size={12} weight="semibold" tintColor={PlatformColor('tertiaryLabel')} />
          </View>
        </View>
        <View style={styles.meter}>
          <View
            style={[
              styles.meterFill,
              { width: `${(total.amountMinor / largestMinor) * 100}%`, backgroundColor: colorOf(total.group) },
            ]}
          />
        </View>
      </View>
    </Pressable>
  );
}

const styles = StyleSheet.create({
  breakdown: { marginTop: 16, gap: 12 },
  barToggle: { flexDirection: 'row', alignItems: 'center', gap: 10, paddingVertical: 8, marginVertical: -8 },
  bar: { flex: 1, flexDirection: 'row', height: 10, borderRadius: 5, overflow: 'hidden', gap: 2 },
  legend: { flexDirection: 'row', flexWrap: 'wrap', rowGap: 6, columnGap: 16, marginTop: -2 },
  legendItem: { flexDirection: 'row', alignItems: 'center', gap: 6 },
  legendSwatch: { width: 8, height: 8, borderRadius: 2 },
  legendLabel: { fontSize: 13, color: colors.secondaryLabel },
  legendAmount: { fontWeight: '600', fontVariant: ['tabular-nums'], color: colors.label },
  group: { borderRadius: 20, borderCurve: 'continuous', overflow: 'hidden', backgroundColor: colors.groupedFill },
  row: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: ICON_GAP,
    paddingHorizontal: ROW_INSET,
    // Extra bottom padding offsets the space above the label's capitals.
    paddingTop: 11,
    paddingBottom: 16,
  },
  currencyRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    paddingHorizontal: ROW_INSET,
    paddingVertical: 12,
  },
  currencyDivider: { left: ROW_INSET },
  pressed: { backgroundColor: colors.fill },
  divider: {
    position: 'absolute',
    top: 0,
    left: ROW_INSET + ICON_SIZE + ICON_GAP,
    right: 0,
    height: StyleSheet.hairlineWidth,
    backgroundColor: colors.separator,
  },
  rowBody: { flex: 1, gap: 8 },
  rowText: { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between' },
  label: { fontSize: 17, lineHeight: 22, color: colors.label },
  amountWithChevron: { flexDirection: 'row', alignItems: 'center', gap: 6 },
  amount: { fontSize: 17, lineHeight: 22, fontVariant: ['tabular-nums'], color: colors.secondaryLabel },
  meter: { height: 4, borderRadius: 2, backgroundColor: colors.fill },
  meterFill: { height: 4, borderRadius: 2 },
});
