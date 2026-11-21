import { Stack } from 'expo-router';
import { SQLiteProvider, type SQLiteDatabase } from 'expo-sqlite';

import { migrateDatabase } from '@/db/database';
import { reparseUnrecognizedSms } from '@/db/sms-store';
import { BankSmsIntentHandler } from '@/sms/bank-sms-intent-handler';

async function prepareDatabase(db: SQLiteDatabase) {
  await migrateDatabase(db);
  await reparseUnrecognizedSms(db);
}

export default function RootLayout() {
  return (
    <SQLiteProvider
      databaseName="spentry.db"
      onInit={prepareDatabase}
      options={{ enableChangeListener: true }}>
      <BankSmsIntentHandler />
      <Stack>
        <Stack.Screen name="index" options={{ title: 'Transactions' }} />
      </Stack>
    </SQLiteProvider>
  );
}
