import { router, useLocalSearchParams } from 'expo-router';
import { useSQLiteContext } from 'expo-sqlite';
import { useCallback, useTransition } from 'react';
import { Alert, StyleSheet, Text, View } from 'react-native';

import { CategoryGrid } from '@/components/category-grid';
import { colors } from '@/constants/colors';
import type { Database } from '@/db/database';
import { getTransactionDetail, setTransactionCategory, type TransactionDetail } from '@/db/sms-store';
import { useDatabaseQuery } from '@/db/use-database-query';
import { describeError } from '@/describe-error';
import type { CategoryId } from '@/transactions/categories';

export default function ChooseCategoryScreen() {
  const { transactionId } = useLocalSearchParams<'/choose-category'>();
  const loadTransaction = useCallback(
    (db: Database) => getTransactionDetail(db, Number(transactionId)),
    [transactionId],
  );
  const transaction = useDatabaseQuery(loadTransaction);

  if (transaction.status === 'loading') return null;
  if (transaction.status === 'error') return <Text style={styles.message}>{transaction.message}</Text>;
  if (!transaction.data) return <Text style={styles.message}>This was deleted.</Text>;
  return <Picker transaction={transaction.data} />;
}

function Picker({ transaction }: { transaction: TransactionDetail }) {
  const db = useSQLiteContext();
  const [isSaving, startSaving] = useTransition();

  const choose = (category: CategoryId) => {
    if (isSaving) return;
    startSaving(async () => {
      try {
        await setTransactionCategory(db, transaction.id, category);
        router.back();
      } catch (error) {
        Alert.alert('Couldn’t change the category', describeError(error));
      }
    });
  };

  return (
    <View style={styles.sheet}>
      <Text style={styles.title}>Category</Text>
      {transaction.kind === 'card' && (
        <Text style={styles.subtitle}>Applies to every purchase from {transaction.merchant}</Text>
      )}
      <View style={styles.grid}>
        <CategoryGrid selected={transaction.category} onPick={choose} />
      </View>
    </View>
  );
}

const styles = StyleSheet.create({
  sheet: { paddingHorizontal: 16, paddingTop: 22, paddingBottom: 28 },
  title: { fontSize: 17, fontWeight: '600', textAlign: 'center', color: colors.label },
  subtitle: { fontSize: 13, textAlign: 'center', color: colors.secondaryLabel, marginTop: 4 },
  grid: { marginTop: 16 },
  message: { padding: 32, textAlign: 'center', fontSize: 15, color: colors.secondaryLabel },
});
