import { Link, router, Stack } from 'expo-router';
import Storage from 'expo-sqlite/kv-store';
import { SymbolView } from 'expo-symbols';
import { useCallback, useState } from 'react';
import { Pressable, ScrollView, SectionList, StyleSheet, Text, useColorScheme, View } from 'react-native';

import { CategoryBreakdown } from '@/components/category-breakdown';
import { DaySectionHeader, RowSeparator } from '@/components/day-section';
import { GlassButton } from '@/components/glass-button';
import { IconsaxIcon } from '@/components/iconsax-icon';
import { SourceFilter } from '@/components/source-filter';
import { TransactionRow } from '@/components/transaction-row';
import { colors, iconHex } from '@/constants/colors';
import type { Database } from '@/db/database';
import { loadTransactionsOverview, type OwedLoans, type Source, type TransactionsOverview } from '@/db/sms-store';
import { useDatabaseQuery } from '@/db/use-database-query';
import { useConversionRates } from '@/settings/conversion-rates';
import { useBankSmsInboxProblem } from '@/sms/bank-sms-inbox-provider';
import { maldivesToday, monthOf, monthTitle, shiftMonth, type Month } from '@/transactions/calendar';
import { groupByDay } from '@/transactions/day-sections';
import {
  formatAmount,
  formatConversionRate,
  HOME_CURRENCY,
  summarizeInHomeCurrency,
  type ConvertedTotal,
} from '@/transactions/money';
import { spendingOf } from '@/transactions/spending';

const CURRENCY_BREAKDOWN_OPEN_KEY = 'home.currencyBreakdownOpen';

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
          <Stack.Toolbar.MenuAction icon="banknote" onPress={() => router.push('/loans')}>
            Loans
          </Stack.Toolbar.MenuAction>
          <Stack.Toolbar.MenuAction icon="message.badge" onPress={() => router.push('/setup')}>
            Set up SMS logging
          </Stack.Toolbar.MenuAction>
          <Stack.Toolbar.MenuAction icon="list.bullet.clipboard" onPress={() => router.push('/capture-log')}>
            Capture log
          </Stack.Toolbar.MenuAction>
          <Stack.Toolbar.MenuAction icon="gearshape" onPress={() => router.push('/settings')}>
            Settings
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
  const { transactions, sources, possibleTransferCount, missedPurchaseCount, unreadableSmsCount, owedLoans } = overview;

  return (
    <SectionList
      showsVerticalScrollIndicator={false}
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
          {owedLoans.count > 0 && <OwedLoansBanner owedLoans={owedLoans} />}
          {possibleTransferCount + missedPurchaseCount + unreadableSmsCount > 0 && (
            <ReviewBanner
              possibleTransferCount={possibleTransferCount}
              missedPurchaseCount={missedPurchaseCount}
              unreadableSmsCount={unreadableSmsCount}
            />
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
  const rates = useConversionRates();
  const [isBreakdownOpen, setIsBreakdownOpen] = useState(
    () => Storage.getItemSync(CURRENCY_BREAKDOWN_OPEN_KEY) === 'true',
  );
  const spending = spendingOf(overview.transactions);
  const { totalMinor, convertedTotals, unconvertedTotals } = summarizeInHomeCurrency(spending, rates);
  const hasConvertedSpending = convertedTotals.some((total) => total.currency !== HOME_CURRENCY);

  const toggleBreakdown = () => {
    Storage.setItemSync(CURRENCY_BREAKDOWN_OPEN_KEY, String(!isBreakdownOpen));
    setIsBreakdownOpen(!isBreakdownOpen);
  };

  const homeTotal = (
    <Text style={styles.summaryTotal}>
      <Text style={styles.summaryCurrency}>{HOME_CURRENCY} </Text>
      {formatAmount(totalMinor)}
    </Text>
  );

  return (
    <View style={styles.summary}>
      <View style={styles.summaryTotals}>
        {hasConvertedSpending ? (
          <Pressable
            onPress={toggleBreakdown}
            accessibilityRole="button"
            accessibilityLabel={`${HOME_CURRENCY} ${formatAmount(totalMinor)}, includes converted currencies`}
            accessibilityState={{ expanded: isBreakdownOpen }}
            style={styles.convertedTotal}>
            {homeTotal}
            <SymbolView
              name={isBreakdownOpen ? 'chevron.up' : 'chevron.down'}
              size={12}
              weight="semibold"
              tintColor="gray"
            />
          </Pressable>
        ) : (
          homeTotal
        )}
        {unconvertedTotals.map((total) => (
          <View key={total.currency} style={styles.foreignTotal}>
            <View style={styles.totalDivider} />
            <Text style={[styles.summaryTotal, styles.foreignTotalAmount]}>
              <Text style={[styles.summaryCurrency, styles.foreignTotalCurrency]}>{total.currency} </Text>
              {formatAmount(total.amountMinor)}
            </Text>
          </View>
        ))}
      </View>
      {hasConvertedSpending && isBreakdownOpen && <CurrencyBreakdown convertedTotals={convertedTotals} />}
      <CategoryBreakdown spending={spending} rates={rates} month={month} source={source} />
    </View>
  );
}

function CurrencyBreakdown({ convertedTotals }: { convertedTotals: ConvertedTotal[] }) {
  return (
    <View style={styles.currencyBreakdown}>
      {convertedTotals.map((total) => (
        <View key={total.currency} style={styles.currencyRow}>
          <Text style={styles.currencyRowLabel}>
            {total.rate === null
              ? `Spent in ${total.currency}`
              : `${total.currency} ${formatAmount(total.amountMinor)} at ${formatConversionRate(total.rate)}`}
          </Text>
          <Text style={styles.currencyRowAmount}>{formatAmount(total.homeAmountMinor)}</Text>
        </View>
      ))}
    </View>
  );
}

function ReviewBanner({
  possibleTransferCount,
  missedPurchaseCount,
  unreadableSmsCount,
}: {
  possibleTransferCount: number;
  missedPurchaseCount: number;
  unreadableSmsCount: number;
}) {
  const parts: string[] = [];
  if (possibleTransferCount > 0) {
    parts.push(possibleTransferCount === 1 ? '1 possible transfer' : `${possibleTransferCount} possible transfers`);
  }
  if (missedPurchaseCount > 0) {
    parts.push(missedPurchaseCount === 1 ? '1 possible missed purchase' : `${missedPurchaseCount} possible missed purchases`);
  }
  if (unreadableSmsCount > 0) parts.push(`${unreadableSmsCount} unreadable SMS`);

  return (
    <View style={[styles.banner, styles.reviewBanner]}>
      <Text style={[styles.bannerText, styles.reviewBannerText]} numberOfLines={1}>
        {parts.join(' · ')}
      </Text>
      <GlassButton label="Review" onPress={() => router.push('/review')} size="small" prominent />
    </View>
  );
}

function OwedLoansBanner({ owedLoans }: { owedLoans: OwedLoans }) {
  const scheme = useColorScheme() === 'dark' ? 'dark' : 'light';
  const loans = owedLoans.count === 1 ? '1 loan' : `${owedLoans.count} loans`;

  return (
    <View style={[styles.banner, styles.loansBanner]}>
      <IconsaxIcon name="moneyReceive" size={20} color={iconHex.repaid[scheme]} />
      <Text style={[styles.bannerText, styles.loansBannerText]} numberOfLines={1}>
        {loans} · {formatAmount(owedLoans.homeCurrencyOwedMinor)} owed to you
      </Text>
      <GlassButton label="Loans" onPress={() => router.push('/loans')} size="small" />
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
  summaryTotals: { flexDirection: 'row', flexWrap: 'wrap', alignItems: 'center', columnGap: 14 },
  convertedTotal: { flexDirection: 'row', alignItems: 'center', gap: 8 },
  foreignTotal: { flexDirection: 'row', alignItems: 'center', gap: 14 },
  totalDivider: { width: StyleSheet.hairlineWidth * 2, height: 26, backgroundColor: colors.separator },
  foreignTotalAmount: { fontSize: 22, letterSpacing: -0.3, color: colors.secondaryLabel },
  foreignTotalCurrency: { fontSize: 15 },
  currencyBreakdown: { marginTop: 6, gap: 2 },
  currencyRow: { flexDirection: 'row', justifyContent: 'space-between', gap: 12 },
  currencyRowLabel: { fontSize: 15, color: colors.secondaryLabel },
  currencyRowAmount: { fontSize: 15, fontVariant: ['tabular-nums'], color: colors.secondaryLabel },
  banner: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 8,
    marginHorizontal: 20,
    marginTop: 16,
    paddingVertical: 10,
    paddingLeft: 14,
    paddingRight: 10,
    borderRadius: 12,
  },
  bannerText: { flex: 1, fontSize: 15, fontWeight: '500' },
  reviewBanner: { backgroundColor: colors.warningSurface },
  reviewBannerText: { color: colors.warningOnSurface },
  loansBanner: { backgroundColor: colors.successSurface },
  loansBannerText: { color: colors.successOnSurface },
});
