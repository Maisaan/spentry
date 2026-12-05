import { useSQLiteContext } from 'expo-sqlite';
import { useEffect, useState } from 'react';

import { describeError } from '@/describe-error';

import { onWriteFinished, type Database } from './database';

type QueryState<T> =
  | { status: 'loading' }
  | { status: 'ready'; data: T }
  | { status: 'error'; message: string };

export function useDatabaseQuery<T>(query: (db: Database) => Promise<T>): QueryState<T> {
  const db = useSQLiteContext();
  const [state, setState] = useState<QueryState<T>>({ status: 'loading' });

  useEffect(() => {
    let latestRequest = 0;
    let unmounted = false;
    const load = async () => {
      const request = ++latestRequest;
      const isCurrent = () => !unmounted && request === latestRequest;
      try {
        const data = await query(db);
        if (isCurrent()) setState({ status: 'ready', data });
      } catch (error) {
        if (isCurrent()) setState({ status: 'error', message: describeError(error) });
      }
    };

    load();
    const unsubscribe = onWriteFinished(load);
    return () => {
      unmounted = true;
      unsubscribe();
    };
  }, [db, query]);

  return state;
}
