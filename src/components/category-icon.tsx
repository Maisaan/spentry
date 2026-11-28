import { SymbolView } from 'expo-symbols';
import { StyleSheet, View } from 'react-native';

import { colors } from '@/constants/colors';
import { categoryById, type CategoryId } from '@/transactions/categories';

export function CategoryIcon({ category, size = 34 }: { category: CategoryId; size?: number }) {
  const { symbol, color } = categoryById(category);

  return (
    <View
      style={[styles.circle, { width: size, height: size, borderRadius: size / 2 }]}
      accessibilityElementsHidden
      importantForAccessibility="no-hide-descendants">
      <SymbolView name={symbol} size={size * 0.48} tintColor={color} />
    </View>
  );
}

const styles = StyleSheet.create({
  circle: { alignItems: 'center', justifyContent: 'center', backgroundColor: colors.fill },
});
