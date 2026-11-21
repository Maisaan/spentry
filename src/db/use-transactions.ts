import { addDatabaseChangeListener, useSQLiteContext } from 'expo-sqlite';
import { useEffect, useState } from 'react';

import { countUnrecognizedSms, listTransactions, type StoredTransaction } from './sms-store';

type TransactionsState = {
  transactions: StoredTransaction[];
  unrecognizedCount: number;
};

export function useTransactions(): TransactionsState {
  const db = useSQLiteContext();
  const [state, setState] = useState<TransactionsState>({ transactions: [], unrecognizedCount: 0 });

  useEffect(() => {
    let unmounted = false;
    const load = async () => {
      const [transactions, unrecognizedCount] = await Promise.all([
        listTransactions(db),
        countUnrecognizedSms(db),
      ]);
      if (!unmounted) setState({ transactions, unrecognizedCount });
    };

    load();
    const subscription = addDatabaseChangeListener(load);
    return () => {
      unmounted = true;
      subscription.remove();
    };
  }, [db]);

  return state;
}
