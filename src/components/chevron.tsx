import { colors } from '@/constants/colors';

import { IconsaxIcon } from './iconsax-icon';

const ICON_BY_DIRECTION = { right: 'arrowRight', up: 'arrowUp', down: 'arrowDown' } as const;

export function Chevron({
  direction = 'right',
  size = 14,
}: {
  direction?: keyof typeof ICON_BY_DIRECTION;
  size?: number;
}) {
  return <IconsaxIcon name={ICON_BY_DIRECTION[direction]} size={size} color={colors.secondaryLabel} />;
}
