import Storage from 'expo-sqlite/kv-store';
import { useMemo, useSyncExternalStore } from 'react';

import { NO_CONVERSION_RATES, parseConversionRate, type ConversionRates } from '@/transactions/money';

const USD_RATE_KEY = 'settings.usdToMvrRate';

const listeners = new Set<() => void>();
let storedUsdRate: string | null | undefined;

function readStoredUsdRate(): string | null {
  if (storedUsdRate === undefined) storedUsdRate = Storage.getItemSync(USD_RATE_KEY);
  return storedUsdRate;
}

function subscribe(listener: () => void) {
  listeners.add(listener);
  return () => listeners.delete(listener);
}

export function getUsdRate(): number | null {
  const stored = readStoredUsdRate();
  return stored === null ? null : parseConversionRate(stored);
}

export function setUsdRate(rate: number | null) {
  if (rate === null) Storage.removeItemSync(USD_RATE_KEY);
  else Storage.setItemSync(USD_RATE_KEY, String(rate));
  storedUsdRate = rate === null ? null : String(rate);
  for (const listener of listeners) listener();
}

export function useConversionRates(): ConversionRates {
  const stored = useSyncExternalStore(subscribe, readStoredUsdRate);
  return useMemo(() => {
    const usdRate = stored === null ? null : parseConversionRate(stored);
    return usdRate === null ? NO_CONVERSION_RATES : new Map([['USD', usdRate]]);
  }, [stored]);
}
