import { Link, Stack } from 'expo-router';
import { useCallback, useState } from 'react';
import { Pressable, ScrollView, SectionList, StyleSheet, Text, View } from 'react-native';

import { TransactionRow } from '@/components/transaction-row';
import { colors } from '@/constants/colors';
import type { Database } from '@/db/database';
import { loadTransactionsOverview, type Card, type TransactionsOverview } from '@/db/sms-store';
import { useDatabaseQuery } from '@/db/use-database-query';
import { useBankSmsInboxProblem } from '@/sms/bank-sms-inbox-provider';
import { dayTitle, maldivesToday, monthOf, monthTitle, shiftMonth } from '@/transactions/calendar';
import { groupByDay } from '@/transactions/day-sections';
import { formatAmount, formatMoney, HOME_CURRENCY, totalsByCurrency } from '@/transactions/money';

export default function TransactionsScreen() {
  const today = maldivesToday(new Date());
  const currentMonth = monthOf(today);
  const [month, setMonth] = useState(currentMonth);
  const [card, setCard] = useState<Card | undefined>();
  const [search, setSearch] = useState('');
  const isSearching = search.trim() !== '';

  const loadOverview = useCallback(
    (db: Database) => loadTransactionsOverview(db, isSearching ? { card, search } : { card, month }),
    [card, isSearching, month, search],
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
            card={card}
            onCardChange={setCard}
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
  card: Card | undefined;
  onCardChange: (card: Card | undefined) => void;
};

function TransactionList({ overview, today, monthName, search, card, onCardChange }: TransactionListProps) {
  const inboxProblem = useBankSmsInboxProblem();
  const { transactions, cards, unrecognizedCount } = overview;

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
          {search === undefined && <MonthSummary overview={overview} card={card} />}
          {cards.length > 1 && <CardFilter cards={cards} selected={card} onChange={onCardChange} />}
          {unrecognizedCount > 0 && <ReviewBanner count={unrecognizedCount} />}
        </View>
      }
      ListEmptyComponent={
        <Text style={styles.message}>
          {emptyMessage({ search, monthName, card, hasAnyTransactions: overview.hasAnyTransactions })}
        </Text>
      }
    />
  );
}

function MonthSummary({ overview, card }: { overview: TransactionsOverview; card: Card | undefined }) {
  const totals = totalsByCurrency(overview.transactions);
  const homeTotal = totals.find((total) => total.currency === HOME_CURRENCY)?.amountMinor ?? 0;
  const foreignTotals = totals.filter((total) => total.currency !== HOME_CURRENCY);
  const spentOn = card ? `spent on ${card.bank} ••${card.cardLast4}` : 'spent';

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

function CardFilter({
  cards,
  selected,
  onChange,
}: {
  cards: Card[];
  selected: Card | undefined;
  onChange: (card: Card | undefined) => void;
}) {
  const isSelected = (card: Card) => selected?.bank === card.bank && selected.cardLast4 === card.cardLast4;

  return (
    <ScrollView horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={styles.chips}>
      <Chip label="All" selected={!selected} onPress={() => onChange(undefined)} />
      {cards.map((card) => (
        <Chip
          key={`${card.bank}-${card.cardLast4}`}
          label={`${card.bank} ••${card.cardLast4}`}
          selected={isSelected(card)}
          onPress={() => onChange(card)}
        />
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

function ReviewBanner({ count }: { count: number }) {
  return (
    <Link href="/review" asChild>
      <Pressable style={styles.review}>
        <Text style={styles.reviewText}>
          {count === 1 ? "1 SMS couldn't be read" : `${count} SMS couldn't be read`}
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
  card,
  hasAnyTransactions,
}: {
  search: string | undefined;
  monthName: string;
  card: Card | undefined;
  hasAnyTransactions: boolean;
}): string {
  if (search !== undefined) return `No purchases match “${search}”.`;
  if (!hasAnyTransactions) return 'No transactions yet. They appear here after your bank SMS automation runs.';
  if (card) return `No purchases on ${card.bank} ••${card.cardLast4} in ${monthName}.`;
  return `No purchases in ${monthName}.`;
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
