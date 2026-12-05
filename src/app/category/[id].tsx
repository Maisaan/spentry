import { Stack, useLocalSearchParams } from 'expo-router';
import { useCallback, useState } from 'react';
import { SectionList, StyleSheet, Text, View } from 'react-native';

import { CategoryIcon } from '@/components/category-icon';
import { DaySectionHeader, RowSeparator } from '@/components/day-section';
import { SourceFilter } from '@/components/source-filter';
import { TransactionRow } from '@/components/transaction-row';
import { colors } from '@/constants/colors';
import type { Database } from '@/db/database';
import { listTransactions, sourceOf, type Source, type StoredTransaction } from '@/db/sms-store';
import { useDatabaseQuery } from '@/db/use-database-query';
import { useConversionRates } from '@/settings/conversion-rates';
import { maldivesToday, monthOf, monthTitle } from '@/transactions/calendar';
import { categoryById, isCategoryId, type CategoryId } from '@/transactions/categories';
import { groupByDay } from '@/transactions/day-sections';
import { formatAmount, HOME_CURRENCY, homeCurrencyTotal } from '@/transactions/money';
import { spendingOf } from '@/transactions/spending';

const MONTH_PARAM = /^\d{4}-\d{2}$/;

export default function CategoryScreen() {
  const params = useLocalSearchParams<{ id: string; month?: string; source?: string }>();
  const category: CategoryId = isCategoryId(params.id) ? params.id : 'other';
  const month = params.month && MONTH_PARAM.test(params.month) ? params.month : monthOf(maldivesToday(new Date()));
  const [sourceName, setSourceName] = useState(params.source || undefined);

  const loadMonth = useCallback((db: Database) => listTransactions(db, { month }), [month]);
  const monthTransactions = useDatabaseQuery(loadMonth);

  return (
    <>
      <Stack.Title large>{categoryById(category).label}</Stack.Title>
      {monthTransactions.status === 'error' && (
        <Text style={[styles.message, styles.error]}>Couldn&apos;t load transactions: {monthTransactions.message}</Text>
      )}
      {monthTransactions.status === 'ready' && (
        <CategoryTransactions
          category={category}
          monthName={monthTitle(month, maldivesToday(new Date()))}
          monthTransactions={monthTransactions.data}
          sourceName={sourceName}
          onSourceChange={setSourceName}
        />
      )}
    </>
  );
}

function CategoryTransactions({
  category,
  monthName,
  monthTransactions,
  sourceName,
  onSourceChange,
}: {
  category: CategoryId;
  monthName: string;
  monthTransactions: StoredTransaction[];
  sourceName: string | undefined;
  onSourceChange: (source: Source | undefined) => void;
}) {
  const today = maldivesToday(new Date());
  const rates = useConversionRates();
  const inCategory = monthTransactions.filter(
    (transaction) => transaction.category === category && !transaction.lending && !transaction.isSelfTransfer,
  );
  const sources = [...new Set(inCategory.map(sourceOf))].sort(cashLast);
  const source = sources.find((candidate) => candidate === sourceName);
  const fromSource = (transaction: StoredTransaction) => !source || sourceOf(transaction) === source;
  const shown = inCategory.filter(fromSource);

  const categoryTotal = homeCurrencyTotal(shown, rates);
  const monthTotal = homeCurrencyTotal(spendingOf(monthTransactions.filter(fromSource)), rates);
  const share = monthTotal > 0 ? Math.round((categoryTotal / monthTotal) * 100) : 0;
  const count = shown.length === 1 ? '1 transaction' : `${shown.length} transactions`;

  return (
    <SectionList
      sections={groupByDay(shown)}
      keyExtractor={(transaction) => String(transaction.id)}
      renderItem={({ item }) => <TransactionRow transaction={item} />}
      renderSectionHeader={({ section }) => <DaySectionHeader section={section} today={today} />}
      ItemSeparatorComponent={RowSeparator}
      contentInsetAdjustmentBehavior="automatic"
      contentContainerStyle={styles.content}
      ListHeaderComponent={
        <View>
          <View style={styles.summary}>
            <CategoryIcon category={category} size={44} />
            <View>
              <Text style={styles.total}>
                <Text style={styles.currency}>{HOME_CURRENCY} </Text>
                {formatAmount(categoryTotal)}
              </Text>
              <Text style={styles.detail}>
                {share}% of {monthName} · {count}
              </Text>
            </View>
          </View>
          {sources.length > 1 && <SourceFilter sources={sources} selected={source} onChange={onSourceChange} />}
        </View>
      }
      ListEmptyComponent={<Text style={styles.message}>Nothing here in {monthName}.</Text>}
    />
  );
}

function cashLast(a: Source, b: Source): number {
  if (a === 'Cash' || b === 'Cash') return a === 'Cash' ? 1 : -1;
  return a.localeCompare(b);
}

const styles = StyleSheet.create({
  content: { paddingBottom: 24 },
  summary: { flexDirection: 'row', alignItems: 'center', gap: 14, paddingHorizontal: 20, paddingTop: 4 },
  total: { fontSize: 32, fontWeight: '600', letterSpacing: -0.6, fontVariant: ['tabular-nums'], color: colors.label },
  currency: { fontSize: 18, fontWeight: '500', letterSpacing: 0, color: colors.secondaryLabel },
  detail: { fontSize: 15, color: colors.secondaryLabel, marginTop: 2 },
  message: { padding: 32, textAlign: 'center', fontSize: 15, color: colors.secondaryLabel },
  error: { color: colors.destructive },
});
