import { Link, router, Stack } from 'expo-router';
import { useCallback, useState } from 'react';
import { ScrollView, SectionList, StyleSheet, Text, View } from 'react-native';

import { CategoryBreakdown } from '@/components/category-breakdown';
import { DaySectionHeader, RowSeparator } from '@/components/day-section';
import { GlassButton } from '@/components/glass-button';
import { SourceFilter } from '@/components/source-filter';
import { TransactionRow } from '@/components/transaction-row';
import { colors } from '@/constants/colors';
import type { Database } from '@/db/database';
import { loadTransactionsOverview, type Source, type TransactionsOverview } from '@/db/sms-store';
import { useDatabaseQuery } from '@/db/use-database-query';
import { useBankSmsInboxProblem } from '@/sms/bank-sms-inbox-provider';
import { maldivesToday, monthOf, monthTitle, shiftMonth, type Month } from '@/transactions/calendar';
import { groupByDay } from '@/transactions/day-sections';
import { formatAmount, formatMoney, HOME_CURRENCY, totalsByCurrency } from '@/transactions/money';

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
      {overview.status === 'error' ? (
        <ScrollView contentInsetAdjustmentBehavior="automatic">
          <Text style={[styles.message, styles.error]}>Couldn&apos;t load transactions: {overview.message}</Text>
        </ScrollView>
      ) : (
        overview.status === 'ready' && (
          <TransactionList
            overview={overview.data}
            today={today}
            month={month}
            monthName={monthTitle(month, today)}
            search={isSearching ? search.trim() : undefined}
            source={source}
            onSourceChange={setSource}
          />
        )
      )}
      {/* Keep after the list: the large title only collapses when the list is the screen's first native view. */}
      <Stack.Toolbar>
        <Stack.Toolbar.SearchBarSlot />
      </Stack.Toolbar>
    </>
  );
}

type TransactionListProps = {
  overview: TransactionsOverview;
  today: string;
  month: Month;
  monthName: string;
  search: string | undefined;
  source: Source | undefined;
  onSourceChange: (source: Source | undefined) => void;
};

function TransactionList({ overview, today, month, monthName, search, source, onSourceChange }: TransactionListProps) {
  const inboxProblem = useBankSmsInboxProblem();
  const { transactions, sources, possibleTransferCount, unreadableSmsCount } = overview;

  return (
    <SectionList
      sections={groupByDay(transactions)}
      keyExtractor={(transaction) => String(transaction.id)}
      renderItem={({ item }) => <TransactionRow transaction={item} />}
      renderSectionHeader={({ section }) => <DaySectionHeader section={section} today={today} />}
      ItemSeparatorComponent={RowSeparator}
      contentInsetAdjustmentBehavior="automatic"
      contentContainerStyle={styles.content}
      ListHeaderComponent={
        <View>
          {inboxProblem && <Text style={[styles.notice, styles.error]}>{inboxProblem}</Text>}
          {search === undefined && <MonthSummary overview={overview} month={month} source={source} />}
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

function MonthSummary({
  overview,
  month,
  source,
}: {
  overview: TransactionsOverview;
  month: Month;
  source: Source | undefined;
}) {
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
      <CategoryBreakdown transactions={overview.transactions} month={month} source={source} />
    </View>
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
    <View style={styles.review}>
      <Text style={styles.reviewText} numberOfLines={1}>
        {parts.join(' · ')}
      </Text>
      <GlassButton label="Review" onPress={() => router.push('/review')} size="small" prominent />
    </View>
  );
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
});
