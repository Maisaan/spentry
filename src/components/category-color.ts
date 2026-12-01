import { useColorScheme } from 'react-native';

import { categoryById, type CategoryId } from '@/transactions/categories';

export function useCategoryColors(): (category: CategoryId) => string {
  const scheme = useColorScheme() === 'dark' ? 'dark' : 'light';
  return (category) => categoryById(category).color[scheme];
}

export function withAlpha(hex: string, alpha: number): string {
  return `${hex}${Math.round(alpha * 255)
    .toString(16)
    .padStart(2, '0')}`;
}
