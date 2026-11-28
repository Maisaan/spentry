import { Link, Stack } from 'expo-router';
import { useCallback, useState } from 'react';
import { Pressable, ScrollView, SectionList, StyleSheet, Text, View } from 'react-native';

import { TransactionRow } from '@/components/transaction-row';
import { colors } from '@/constants/colors';
import type { Database } from '@/db/database';
import { loadTransactionsOverview, type TransactionsOverview } from '@/db/sms-store';
import { useDatabaseQuery } from '@/db/use-database-query';
import { useBankSmsInboxProblem } from '@/sms/bank-sms-inbox-provider';
import type { Bank } from '@/sms/card-transaction';
import { dayTitle, maldivesToday, monthOf, monthTitle, shiftMonth } from '@/transactions/calendar';
import { groupByDay } from '@/transactions/day-sections';
import { formatAmount, formatMoney, HOME_CURRENCY, totalsByCurrency } from '@/transactions/money';

export default function TransactionsScreen() {
  const today = maldivesToday(new Date());
  const currentMonth = monthOf(today);
  const [month, setMonth] = useState(currentMonth);
  const [bank, setBank] = useState<Bank | undefined>();
  const [search, setSearch] = useState('');
  const isSearching = search.trim() !== '';

  const loadOverview = useCallback(
    (db: Database) => loadTransactionsOverview(db, isSearching ? { bank, search } : { bank, month }),
    [bank, isSearching, month, search],
  );
  const overview = useDatabaseQuery(loadOverview);

  return (
    <>
      <Stack.Title large>{monthTitle(month, today)}</Stack.Title>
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
            bank={bank}
            onBankChange={setBank}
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
  bank: Bank | undefined;
  onBankChange: (bank: Bank | undefined) => void;
};

function TransactionList({ overview, today, monthName, search, bank, onBankChange }: TransactionListProps) {
  const inboxProblem = useBankSmsInboxProblem();
  const { transactions, banks, possibleTransferCount, unreadableSmsCount } = overview;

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
          {search === undefined && <MonthSummary overview={overview} bank={bank} />}
          {banks.length > 1 && <BankFilter banks={banks} selected={bank} onChange={onBankChange} />}
          {possibleTransferCount + unreadableSmsCount > 0 && (
            <ReviewBanner possibleTransferCount={possibleTransferCount} unreadableSmsCount={unreadableSmsCount} />
          )}
        </View>
      }
      ListEmptyComponent={
        <Text style={styles.message}>
          {emptyMessage({ search, monthName, bank, hasAnyTransactions: overview.hasAnyTransactions })}
        </Text>
      }
    />
  );
}

function MonthSummary({ overview, bank }: { overview: TransactionsOverview; bank: Bank | undefined }) {
  const totals = totalsByCurrency(overview.transactions);
  const homeTotal = totals.find((total) => total.currency === HOME_CURRENCY)?.amountMinor ?? 0;
  const foreignTotals = totals.filter((total) => total.currency !== HOME_CURRENCY);
  const spentOn = bank ? `spent from ${bank}` : 'spent';

  return (
    <View style={styles.summary}>
      <Text style={styles.summaryTotal}>
        <Text style={styles.summaryCurrency}>{HOME_CURRENCY} </Text>
        {formatAmount(homeTotal)}
      </Text>
      <Text style={styles.summaryDetail}>
        {[spentOn, ...foreignTotals.map((total) => `plus ${formatMoney(total)}`)].join(' · ')}
      </Text>
    </View>
  );
}

function BankFilter({
  banks,
  selected,
  onChange,
}: {
  banks: Bank[];
  selected: Bank | undefined;
  onChange: (bank: Bank | undefined) => void;
}) {
  return (
    <ScrollView horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={styles.chips}>
      <Chip label="All" selected={!selected} onPress={() => onChange(undefined)} />
      {banks.map((bank) => (
        <Chip key={bank} label={bank} selected={selected === bank} onPress={() => onChange(bank)} />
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
  bank,
  hasAnyTransactions,
}: {
  search: string | undefined;
  monthName: string;
  bank: Bank | undefined;
  hasAnyTransactions: boolean;
}): string {
  if (search !== undefined) return `Nothing matches “${search}”.`;
  if (!hasAnyTransactions) return 'No transactions yet. They appear here after your bank SMS automation runs.';
  if (bank) return `Nothing from ${bank} in ${monthName}.`;
  return `Nothing spent in ${monthName}.`;
}

const styles = StyleSheet.create({
  content: { paddingBottom: 24 },
  notice: { paddingHorizontal: 20, paddingTop: 12, fontSize: 15 },
  error: { color: colors.destructive },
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
