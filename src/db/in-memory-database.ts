/// <reference types="node" />

import { DatabaseSync } from 'node:sqlite';

import type { Database, SqlParam } from './database';

export function createInMemoryDatabase(): Database {
  const sqlite = new DatabaseSync(':memory:');
  return {
    async execAsync(source) {
      sqlite.exec(source);
    },
    async runAsync(source, ...params: SqlParam[]) {
      const result = sqlite.prepare(source).run(...params);
      return { changes: Number(result.changes), lastInsertRowId: Number(result.lastInsertRowid) };
    },
    async getFirstAsync<T>(source: string, ...params: SqlParam[]) {
      return (sqlite.prepare(source).get(...params) as T | undefined) ?? null;
    },
    async getAllAsync<T>(source: string, ...params: SqlParam[]) {
      return sqlite.prepare(source).all(...params) as T[];
    },
    async withTransactionAsync(task) {
      sqlite.exec('BEGIN');
      try {
        await task();
        sqlite.exec('COMMIT');
      } catch (error) {
        sqlite.exec('ROLLBACK');
        throw error;
      }
    },
  };
}
