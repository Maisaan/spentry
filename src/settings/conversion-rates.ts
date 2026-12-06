import Storage from 'expo-sqlite/kv-store';
import { useMemo, useSyncExternalStore } from 'react';

import { NO_CONVERSION_RATES, parseConversionRate, type ConversionRates } from '@/transactions/money';

const USD_RATE_KEY = 'settings.usdToMvrRate';
const CONVERTS_USD_KEY = 'settings.convertsUsd';

const listeners = new Set<() => void>();
let storedUsdRate: string | null | undefined;
let storedConvertsUsd: string | null | undefined;

function readStoredUsdRate(): string | null {
  if (storedUsdRate === undefined) storedUsdRate = Storage.getItemSync(USD_RATE_KEY);
  return storedUsdRate;
}

// Before the switch existed, a saved rate meant converting, so an unset switch follows the rate.
function convertsUsd(): boolean {
  if (storedConvertsUsd === undefined) storedConvertsUsd = Storage.getItemSync(CONVERTS_USD_KEY);
  return storedConvertsUsd === null ? readStoredUsdRate() !== null : storedConvertsUsd === 'true';
}

function notifyListeners() {
  for (const listener of listeners) listener();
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
  notifyListeners();
}

export function setConvertsUsd(converts: boolean) {
  storedConvertsUsd = String(converts);
  Storage.setItemSync(CONVERTS_USD_KEY, storedConvertsUsd);
  notifyListeners();
}

export function useConvertsUsd(): boolean {
  return useSyncExternalStore(subscribe, convertsUsd);
}

export function useConversionRates(): ConversionRates {
  const stored = useSyncExternalStore(subscribe, readStoredUsdRate);
  const converts = useConvertsUsd();
  return useMemo(() => {
    const usdRate = converts && stored !== null ? parseConversionRate(stored) : null;
    return usdRate === null ? NO_CONVERSION_RATES : new Map([['USD', usdRate]]);
  }, [converts, stored]);
}
