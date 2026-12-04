import Storage from 'expo-sqlite/kv-store';
import { useSyncExternalStore } from 'react';

const REQUIRE_FACE_ID_KEY = 'settings.requireFaceId';
const NOT_REQUIRED = 'false';

const listeners = new Set<() => void>();
let storedRequirement: string | null | undefined;

function readStoredRequirement(): string | null {
  if (storedRequirement === undefined) storedRequirement = Storage.getItemSync(REQUIRE_FACE_ID_KEY);
  return storedRequirement;
}

function subscribe(listener: () => void) {
  listeners.add(listener);
  return () => listeners.delete(listener);
}

export function isFaceIdRequired(): boolean {
  return readStoredRequirement() !== NOT_REQUIRED;
}

export function setFaceIdRequired(isRequired: boolean) {
  if (isRequired) Storage.removeItemSync(REQUIRE_FACE_ID_KEY);
  else Storage.setItemSync(REQUIRE_FACE_ID_KEY, NOT_REQUIRED);
  storedRequirement = isRequired ? null : NOT_REQUIRED;
  for (const listener of listeners) listener();
}

export function useIsFaceIdRequired(): boolean {
  return useSyncExternalStore(subscribe, isFaceIdRequired);
}
