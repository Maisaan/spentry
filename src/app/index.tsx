import { Link } from 'expo-router';
import { FlatList, StyleSheet, Text, View } from 'react-native';

import { TransactionRow } from '@/components/transaction-row';
import { colors } from '@/constants/colors';
import { loadTransactionsOverview } from '@/db/sms-store';
import { useDatabaseQuery } from '@/db/use-database-query';
import { useBankSmsInboxProblem } from '@/sms/bank-sms-inbox-provider';

export default function TransactionsScreen() {
  const overview = useDatabaseQuery(loadTransactionsOverview);
  const inboxProblem = useBankSmsInboxProblem();

  if (overview.status === 'loading') return null;

  if (overview.status === 'error') {
    return <Text style={[styles.message, styles.error]}>Couldn&apos;t load transactions: {overview.message}</Text>;
  }

  const { transactions, unrecognizedCount } = overview.data;

  return (
    <FlatList
      data={transactions}
      keyExtractor={(transaction) => String(transaction.id)}
      renderItem={({ item }) => <TransactionRow transaction={item} />}
      contentInsetAdjustmentBehavior="automatic"
      ListHeaderComponent={
        <View>
          {inboxProblem && <Text style={[styles.notice, styles.error]}>{inboxProblem}</Text>}
          {unrecognizedCount > 0 && (
            <Link href="/unrecognized" style={[styles.notice, styles.warning]}>
              {unrecognizedCount} SMS not recognized. Review ›
            </Link>
          )}
        </View>
      }
      ListEmptyComponent={
        <Text style={styles.message}>
          No transactions yet. They appear here after your bank SMS automation runs.
        </Text>
      }
    />
  );
}

const styles = StyleSheet.create({
  notice: { paddingHorizontal: 16, paddingVertical: 12, fontSize: 15 },
  warning: { color: colors.warning },
  error: { color: colors.destructive },
  message: { padding: 32, textAlign: 'center', color: colors.secondaryLabel },
});
