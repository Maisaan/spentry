import { backupDatabaseAsync, deleteDatabaseAsync, openDatabaseAsync, type SQLiteDatabase } from 'expo-sqlite';
import { Share } from 'react-native';

import { maldivesToday } from '@/transactions/calendar';

/** Kept beside spentry.db, in the folder excluded from iCloud and computer backups. */
export async function snapshotDatabase(db: SQLiteDatabase, name: string): Promise<void> {
  await copyDatabase(db, name);
}

/** Opens the share sheet with a copy of the database, then deletes the copy. */
export async function exportDatabase(db: SQLiteDatabase): Promise<void> {
  const name = `spentry-${maldivesToday(new Date())}.db`;
  const path = await copyDatabase(db, name);
  try {
    await Share.share({ url: `file://${path}` });
  } finally {
    await deleteDatabaseAsync(name, directoryOf(db));
  }
}

async function copyDatabase(db: SQLiteDatabase, name: string): Promise<string> {
  const directory = directoryOf(db);
  const copy = await openDatabaseAsync(name, undefined, directory);
  try {
    await backupDatabaseAsync({ sourceDatabase: db, destDatabase: copy });
  } finally {
    await copy.closeAsync();
  }
  return `${directory}/${name}`;
}

function directoryOf(db: SQLiteDatabase): string {
  return db.databasePath.slice(0, db.databasePath.lastIndexOf('/'));
}
