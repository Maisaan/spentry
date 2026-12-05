import { SectionList, StyleSheet, Text, View } from 'react-native';

import { RowSeparator } from '@/components/day-section';
import { TransactionRow } from '@/components/transaction-row';
import { colors } from '@/constants/colors';
import type { Database } from '@/db/database';
import { listTransactions, type StoredTransaction } from '@/db/sms-store';
import { useDatabaseQuery } from '@/db/use-database-query';
import { dayTitle, maldivesToday } from '@/transactions/calendar';
import { useConversionRates } from '@/settings/conversion-rates';
import { formatAmount, HOME_CURRENCY, homeCurrencyTotal } from '@/transactions/money';

const loadLoans = (db: Database) => listTransactions(db, { onlyLoans: true });

export default function LoansScreen() {
  const loans = useDatabaseQuery(loadLoans);
  const rates = useConversionRates();

  if (loans.status === 'loading') return null;
  if (loans.status === 'error') {
    return <Text style={[styles.message, styles.error]}>Couldn&apos;t load loans: {loans.message}</Text>;
  }

  const owed = loans.data.filter((t) => t.loan && t.loan.owedMinor > 0);
  const repaid = loans.data.filter((t) => t.loan?.owedMinor === 0);
  const homeOwed = homeCurrencyTotal(
    owed.map(({ currency, loan }) => ({ currency, amountMinor: loan?.owedMinor ?? 0 })),
    rates,
  );
  const today = maldivesToday(new Date());
  const sections = [
    { title: 'Owed', data: owed },
    { title: 'Repaid', data: repaid },
  ].filter((section) => section.data.length > 0);

  return (
    <SectionList
      sections={sections}
      keyExtractor={(transaction) => String(transaction.id)}
      renderItem={({ item }) => <TransactionRow transaction={item} detail={loanProgress(item, today)} />}
      renderSectionHeader={({ section }) => <Text style={styles.sectionTitle}>{section.title}</Text>}
      ItemSeparatorComponent={RowSeparator}
      stickySectionHeadersEnabled={false}
      contentInsetAdjustmentBehavior="automatic"
      contentContainerStyle={styles.content}
      ListHeaderComponent={
        <View style={styles.summary}>
          <Text style={styles.total}>
            <Text style={styles.currency}>{HOME_CURRENCY} </Text>
            {formatAmount(homeOwed)}
          </Text>
          <Text style={styles.detail}>owed to you</Text>
        </View>
      }
      ListEmptyComponent={
        <Text style={styles.message}>No loans yet. Open a transaction and turn on Loan to track it here.</Text>
      }
    />
  );
}

function loanProgress(transaction: StoredTransaction, today: string): string {
  const lentOn = dayTitle(transaction.occurredAt.slice(0, 10), today);
  const { loan } = transaction;
  if (!loan || loan.returnedMinor === 0) return `${lentOn} · nothing back yet`;
  if (loan.owedMinor === 0 && loan.lastReturnedAt) {
    const repaidOn = dayTitle(loan.lastReturnedAt.slice(0, 10), today);
    return `${lentOn} · repaid ${repaidOn === 'Today' || repaidOn === 'Yesterday' ? repaidOn.toLowerCase() : repaidOn}`;
  }
  return `${lentOn} · ${formatAmount(loan.returnedMinor)} of ${formatAmount(transaction.amountMinor)} back`;
}

const styles = StyleSheet.create({
  content: { paddingBottom: 24 },
  summary: { paddingHorizontal: 20, paddingTop: 4 },
  total: { fontSize: 32, fontWeight: '600', letterSpacing: -0.6, fontVariant: ['tabular-nums'], color: colors.label },
  currency: { fontSize: 18, fontWeight: '500', letterSpacing: 0, color: colors.secondaryLabel },
  detail: { fontSize: 15, color: colors.secondaryLabel, marginTop: 2 },
  sectionTitle: {
    fontSize: 13,
    fontWeight: '600',
    textTransform: 'uppercase',
    color: colors.secondaryLabel,
    paddingHorizontal: 20,
    paddingTop: 20,
    paddingBottom: 6,
  },
  message: { padding: 32, textAlign: 'center', fontSize: 15, color: colors.secondaryLabel },
  error: { color: colors.destructive },
});
