import { View } from 'react-native';

import { spendingGroupById, type SpendingGroupId } from '@/transactions/spending';

import { useCategoryColors, withAlpha } from './category-color';
import { IconsaxIcon } from './iconsax-icon';

const TILE_TINT = 0.2;

export function CategoryIcon({ category, size = 34 }: { category: SpendingGroupId; size?: number }) {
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
      <IconsaxIcon name={spendingGroupById(category).icon} size={size * 0.56} color={color} />
    </View>
  );
}
