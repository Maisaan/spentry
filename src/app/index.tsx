import { FlatList, StyleSheet, Text } from 'react-native';

import { TransactionRow } from '@/components/transaction-row';
import { useTransactions } from '@/db/use-transactions';

export default function TransactionsScreen() {
  const { transactions, unrecognizedCount } = useTransactions();

  return (
    <FlatList
      data={transactions}
      keyExtractor={(transaction) => String(transaction.id)}
      renderItem={({ item }) => <TransactionRow transaction={item} />}
      contentInsetAdjustmentBehavior="automatic"
      ListHeaderComponent={
        unrecognizedCount > 0 ? (
          <Text style={styles.notice}>{unrecognizedCount} SMS not recognized yet</Text>
        ) : undefined
      }
      ListEmptyComponent={
        <Text style={styles.empty}>
          No transactions yet. They appear here after your bank SMS automation runs.
        </Text>
      }
    />
  );
}

const styles = StyleSheet.create({
  notice: { padding: 16, color: '#a15c00' },
  empty: { padding: 32, textAlign: 'center', color: '#666' },
});
