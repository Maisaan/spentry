import { useColorScheme } from 'react-native';

import { spendingGroupById, type SpendingGroupId } from '@/transactions/spending';

export function useCategoryColors(): (group: SpendingGroupId) => string {
  const scheme = useColorScheme() === 'dark' ? 'dark' : 'light';
  return (group) => spendingGroupById(group).color[scheme];
}

export function withAlpha(hex: string, alpha: number): string {
  return `${hex}${Math.round(alpha * 255)
    .toString(16)
    .padStart(2, '0')}`;
}
