import { GlassView } from 'expo-glass-effect';
import { Pressable, StyleSheet, Text, View } from 'react-native';

import { colors } from '@/constants/colors';
import { CATEGORIES, type CategoryId } from '@/transactions/categories';

import { CategoryIcon } from './category-icon';

type CategoryGridProps = {
  selected: CategoryId | null;
  onPick: (category: CategoryId) => void;
  compact?: boolean;
};

export function CategoryGrid({ selected, onPick, compact = false }: CategoryGridProps) {
  return (
    <View style={styles.grid} accessibilityRole="radiogroup">
      {CATEGORIES.map(({ id, label }) => {
        const isSelected = id === selected;
        return (
          <Pressable
            key={id}
            onPress={() => onPick(id)}
            accessibilityRole="radio"
            accessibilityLabel={label}
            accessibilityState={{ selected: isSelected }}
            style={({ pressed }) => [styles.cell, compact && styles.compactCell, pressed && styles.pressed]}>
            {isSelected && <GlassView style={styles.selectedGlass} />}
            <CategoryIcon category={id} size={compact ? 42 : 52} />
            <Text style={[styles.label, compact && styles.compactLabel]} numberOfLines={1}>
              {label}
            </Text>
          </Pressable>
        );
      })}
    </View>
  );
}

const styles = StyleSheet.create({
  grid: { flexDirection: 'row', flexWrap: 'wrap', rowGap: 6 },
  cell: { width: '33.333%', alignItems: 'center', gap: 8, paddingVertical: 12, borderRadius: 16, borderCurve: 'continuous' },
  selectedGlass: { position: 'absolute', top: 0, right: 0, bottom: 0, left: 0, borderRadius: 16 },
  compactCell: { width: '25%', gap: 6, paddingVertical: 8 },
  pressed: { opacity: 0.6 },
  label: { fontSize: 13, color: colors.label },
  compactLabel: { fontSize: 11 },
});
