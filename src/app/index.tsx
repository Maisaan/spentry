import { Link, router, Stack } from 'expo-router';
import { useCallback, useState } from 'react';
import { Pressable, ScrollView, SectionList, StyleSheet, Text, View, type ColorValue } from 'react-native';

import { TransactionRow } from '@/components/transaction-row';
import { colors } from '@/constants/colors';
import type { Database } from '@/db/database';
import { loadTransactionsOverview, type Source, type TransactionsOverview } from '@/db/sms-store';
import { useDatabaseQuery } from '@/db/use-database-query';
import { useBankSmsInboxProblem } from '@/sms/bank-sms-inbox-provider';
import { dayTitle, maldivesToday, monthOf, monthTitle, shiftMonth } from '@/transactions/calendar';
import { groupByDay } from '@/transactions/day-sections';
import { categoryById } from '@/transactions/categories';
import { homeCurrencyTotalsByCategory } from '@/transactions/category-totals';
import { formatAmount, formatMoney, formatRoundedAmount, HOME_CURRENCY, totalsByCurrency } from '@/transactions/money';

export default function TransactionsScreen() {
  const today = maldivesToday(new Date());
  const currentMonth = monthOf(today);
  const [month, setMonth] = useState(currentMonth);
  const [source, setSource] = useState<Source | undefined>();
  const [search, setSearch] = useState('');
  const isSearching = search.trim() !== '';

  const loadOverview = useCallback(
    (db: Database) => loadTransactionsOverview(db, isSearching ? { source, search } : { source, month }),
    [isSearching, month, search, source],
  );
  const overview = useDatabaseQuery(loadOverview);

  return (
    <>
      <Stack.Title large>{monthTitle(month, today)}</Stack.Title>
      <Stack.Toolbar placement="left">
        <Stack.Toolbar.Menu icon="ellipsis" accessibilityLabel="More">
          <Stack.Toolbar.MenuAction icon="message.badge" onPress={() => router.push('/setup')}>
            Set up SMS logging
          </Stack.Toolbar.MenuAction>
        </Stack.Toolbar.Menu>
        <Stack.Toolbar.Button icon="plus" accessibilityLabel="Add cash spending" onPress={() => router.push('/add')} />
      </Stack.Toolbar>
      <Stack.Toolbar placement="right">
        <Stack.Toolbar.Button
          icon="chevron.left"
          accessibilityLabel="Previous month"
          hidden={isSearching}
          disabled={overview.status === 'ready' && !overview.data.hasEarlierTransactions}
          onPress={() => setMonth(shiftMonth(month, -1))}
        />
        <Stack.Toolbar.Button
          icon="chevron.right"
          accessibilityLabel="Next month"
          hidden={isSearching}
          disabled={month >= currentMonth}
          onPress={() => setMonth(shiftMonth(month, 1))}
        />
      </Stack.Toolbar>
      <Stack.SearchBar placeholder="Search transactions" onChangeText={(event) => setSearch(event.nativeEvent.text)} />
      <Stack.Toolbar>
        <Stack.Toolbar.SearchBarSlot />
      </Stack.Toolbar>

      {overview.status === 'error' ? (
        <ScrollView contentInsetAdjustmentBehavior="automatic">
          <Text style={[styles.message, styles.error]}>Couldn&apos;t load transactions: {overview.message}</Text>
        </ScrollView>
      ) : (
        overview.status === 'ready' && (
          <TransactionList
            overview={overview.data}
            today={today}
            monthName={monthTitle(month, today)}
            search={isSearching ? search.trim() : undefined}
            source={source}
            onSourceChange={setSource}
          />
        )
      )}
    </>
  );
}

type TransactionListProps = {
  overview: TransactionsOverview;
  today: string;
  monthName: string;
  search: string | undefined;
  source: Source | undefined;
  onSourceChange: (source: Source | undefined) => void;
};

function TransactionList({ overview, today, monthName, search, source, onSourceChange }: TransactionListProps) {
  const inboxProblem = useBankSmsInboxProblem();
  const { transactions, sources, possibleTransferCount, unreadableSmsCount } = overview;

  return (
    <SectionList
      sections={groupByDay(transactions)}
      keyExtractor={(transaction) => String(transaction.id)}
      renderItem={({ item }) => <TransactionRow transaction={item} />}
      renderSectionHeader={({ section }) => (
        <View style={styles.dayHeader}>
          <Text style={styles.dayTitle}>{dayTitle(section.date, today)}</Text>
          <Text style={styles.dayTitle}>{section.totals.map(formatMoney).join(' · ')}</Text>
        </View>
      )}
      ItemSeparatorComponent={RowSeparator}
      contentInsetAdjustmentBehavior="automatic"
      contentContainerStyle={styles.content}
      ListHeaderComponent={
        <View>
          {inboxProblem && <Text style={[styles.notice, styles.error]}>{inboxProblem}</Text>}
          {search === undefined && <MonthSummary overview={overview} source={source} />}
          {sources.length > 1 && <SourceFilter sources={sources} selected={source} onChange={onSourceChange} />}
          {possibleTransferCount + unreadableSmsCount > 0 && (
            <ReviewBanner possibleTransferCount={possibleTransferCount} unreadableSmsCount={unreadableSmsCount} />
          )}
        </View>
      }
      ListEmptyComponent={
        <View style={styles.empty}>
          <Text style={styles.message}>
            {emptyMessage({ search, monthName, source, hasAnyTransactions: overview.hasAnyTransactions })}
          </Text>
          {!overview.hasAnyTransactions && (
            <Link href="/setup" style={styles.emptyAction}>
              Set up SMS logging
            </Link>
          )}
        </View>
      }
    />
  );
}

function MonthSummary({ overview, source }: { overview: TransactionsOverview; source: Source | undefined }) {
  const totals = totalsByCurrency(overview.transactions);
  const homeTotal = totals.find((total) => total.currency === HOME_CURRENCY)?.amountMinor ?? 0;
  const foreignTotals = totals.filter((total) => total.currency !== HOME_CURRENCY);
  const spentOn = source === 'Cash' ? 'spent in cash' : source ? `spent from ${source}` : 'spent';

  return (
    <View style={styles.summary}>
      <Text style={styles.summaryTotal}>
        <Text style={styles.summaryCurrency}>{HOME_CURRENCY} </Text>
        {formatAmount(homeTotal)}
      </Text>
      <Text style={styles.summaryDetail}>
        {[spentOn, ...foreignTotals.map((total) => `plus ${formatMoney(total)}`)].join(' · ')}
      </Text>
      <CategoryBreakdown overview={overview} />
    </View>
  );
}

const LEGEND_SIZE = 4;

function CategoryBreakdown({ overview }: { overview: TransactionsOverview }) {
  const totals = homeCurrencyTotalsByCategory(overview.transactions);
  if (totals.length === 0) return null;

  const legend = totals.slice(0, LEGEND_SIZE);
  const restMinor = totals.slice(LEGEND_SIZE).reduce((sum, total) => sum + total.amountMinor, 0);

  return (
    <View style={styles.breakdown}>
      <View style={styles.breakdownBar} accessibilityElementsHidden importantForAccessibility="no-hide-descendants">
        {totals.map((total) => (
          <View
            key={total.category}
            style={{ flex: total.amountMinor, backgroundColor: categoryById(total.category).color }}
          />
        ))}
      </View>
      <View style={styles.legend}>
        {legend.map((total) => (
          <LegendItem
            key={total.category}
            color={categoryById(total.category).color}
            label={categoryById(total.category).label}
            amountMinor={total.amountMinor}
          />
        ))}
        {restMinor > 0 && <LegendItem color={colors.fill} label="Everything else" amountMinor={restMinor} />}
      </View>
    </View>
  );
}

function LegendItem({ color, label, amountMinor }: { color: string | ColorValue; label: string; amountMinor: number }) {
  return (
    <View style={styles.legendItem} accessible accessibilityLabel={`${label}, ${formatAmount(amountMinor)}`}>
      <View style={[styles.legendSwatch, { backgroundColor: color }]} />
      <Text style={styles.legendLabel} numberOfLines={1}>
        {label}
      </Text>
      <Text style={styles.legendAmount}>{formatRoundedAmount(amountMinor)}</Text>
    </View>
  );
}

function SourceFilter({
  sources,
  selected,
  onChange,
}: {
  sources: Source[];
  selected: Source | undefined;
  onChange: (source: Source | undefined) => void;
}) {
  return (
    <ScrollView horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={styles.chips}>
      <Chip label="All" selected={!selected} onPress={() => onChange(undefined)} />
      {sources.map((source) => (
        <Chip key={source} label={source} selected={selected === source} onPress={() => onChange(source)} />
      ))}
    </ScrollView>
  );
}

function Chip({ label, selected, onPress }: { label: string; selected: boolean; onPress: () => void }) {
  return (
    <Pressable
      onPress={onPress}
      accessibilityRole="button"
      accessibilityState={{ selected }}
      style={[styles.chip, selected && styles.chipSelected]}>
      <Text style={[styles.chipLabel, selected && styles.chipLabelSelected]}>{label}</Text>
    </Pressable>
  );
}

function ReviewBanner({
  possibleTransferCount,
  unreadableSmsCount,
}: {
  possibleTransferCount: number;
  unreadableSmsCount: number;
}) {
  const parts: string[] = [];
  if (possibleTransferCount > 0) {
    parts.push(possibleTransferCount === 1 ? '1 possible transfer' : `${possibleTransferCount} possible transfers`);
  }
  if (unreadableSmsCount > 0) parts.push(`${unreadableSmsCount} unreadable SMS`);

  return (
    <Link href="/review" asChild>
      <Pressable style={styles.review}>
        <Text style={styles.reviewText} numberOfLines={1}>
          {parts.join(' · ')}
        </Text>
        <View style={styles.reviewButton}>
          <Text style={styles.reviewButtonText}>Review</Text>
        </View>
      </Pressable>
    </Link>
  );
}

function RowSeparator() {
  return <View style={styles.separator} />;
}

function emptyMessage({
  search,
  monthName,
  source,
  hasAnyTransactions,
}: {
  search: string | undefined;
  monthName: string;
  source: Source | undefined;
  hasAnyTransactions: boolean;
}): string {
  if (search !== undefined) return `Nothing matches “${search}”.`;
  if (!hasAnyTransactions) return 'No transactions yet. They appear once Shortcuts passes your bank texts to Spentry.';
  if (source) return `Nothing from ${source} in ${monthName}.`;
  return `Nothing spent in ${monthName}.`;
}

const styles = StyleSheet.create({
  content: { paddingBottom: 24 },
  notice: { paddingHorizontal: 20, paddingTop: 12, fontSize: 15 },
  error: { color: colors.destructive },
  empty: { alignItems: 'center', gap: 4 },
  emptyAction: { fontSize: 17, fontWeight: '600', color: colors.tint, paddingBottom: 32 },
  message: { padding: 32, textAlign: 'center', fontSize: 15, color: colors.secondaryLabel },
  summary: { paddingHorizontal: 20, paddingTop: 4 },
  summaryTotal: {
    fontSize: 32,
    fontWeight: '600',
    letterSpacing: -0.6,
    fontVariant: ['tabular-nums'],
    color: colors.label,
  },
  summaryCurrency: { fontSize: 18, fontWeight: '500', letterSpacing: 0, color: colors.secondaryLabel },
  summaryDetail: { fontSize: 15, color: colors.secondaryLabel, marginTop: 2 },
  breakdown: { marginTop: 16, gap: 10 },
  breakdownBar: { flexDirection: 'row', height: 8, borderRadius: 4, overflow: 'hidden', gap: 2 },
  legend: { flexDirection: 'row', flexWrap: 'wrap', rowGap: 6, columnGap: 16 },
  legendItem: { flexDirection: 'row', alignItems: 'center', gap: 6, width: '46%' },
  legendSwatch: { width: 8, height: 8, borderRadius: 2 },
  legendLabel: { flex: 1, fontSize: 13, color: colors.label },
  legendAmount: { fontSize: 13, fontWeight: '600', fontVariant: ['tabular-nums'], color: colors.label },
  chips: { gap: 8, paddingHorizontal: 20, paddingTop: 16 },
  chip: { borderRadius: 16, paddingHorizontal: 13, paddingVertical: 7, backgroundColor: colors.fill },
  chipSelected: { backgroundColor: colors.label },
  chipLabel: { fontSize: 14, fontWeight: '500', color: colors.label },
  chipLabelSelected: { color: colors.background },
  review: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    marginHorizontal: 20,
    marginTop: 16,
    paddingVertical: 10,
    paddingLeft: 14,
    paddingRight: 10,
    borderRadius: 12,
    backgroundColor: colors.warningSurface,
  },
  reviewText: { fontSize: 15, fontWeight: '500', color: colors.warningOnSurface },
  reviewButton: { borderRadius: 14, paddingHorizontal: 12, paddingVertical: 5, backgroundColor: colors.warningOnSurface },
  reviewButtonText: { fontSize: 14, fontWeight: '600', color: colors.background },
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
