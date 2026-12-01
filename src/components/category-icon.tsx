import { View } from 'react-native';

import { categoryById, type CategoryId } from '@/transactions/categories';

import { useCategoryColors, withAlpha } from './category-color';
import { IconsaxIcon } from './iconsax-icon';

const TILE_TINT = 0.2;

export function CategoryIcon({ category, size = 34 }: { category: CategoryId; size?: number }) {
  const color = useCategoryColors()(category);

  return (
    <View
      style={{
        width: size,
        height: size,
        borderRadius: size / 2,
        alignItems: 'center',
        justifyContent: 'center',
        backgroundColor: withAlpha(color, TILE_TINT),
      }}
      accessibilityElementsHidden
      importantForAccessibility="no-hide-descendants">
      <IconsaxIcon name={categoryById(category).icon} size={size * 0.56} color={color} />
    </View>
  );
}
