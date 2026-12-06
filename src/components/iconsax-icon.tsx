import type { ColorValue } from 'react-native';
import Svg, { Path } from 'react-native-svg';

import { ICONSAX_BULK, type IconsaxIconName } from './iconsax-bulk-paths';
import { ICONSAX_OUTLINE } from './iconsax-outline-paths';

type DrawnIconName = IconsaxIconName | keyof typeof ICONSAX_OUTLINE;

const ICONSAX_PATHS: Record<DrawnIconName, readonly { d: string; opacity?: number }[]> = {
  ...ICONSAX_BULK,
  ...ICONSAX_OUTLINE,
};

export function IconsaxIcon({ name, size, color }: { name: DrawnIconName; size: number; color: ColorValue }) {
  return (
    <Svg width={size} height={size} viewBox="0 0 24 24" fill="none">
      {ICONSAX_PATHS[name].map((path) => (
        <Path key={path.d} d={path.d} opacity={path.opacity} fill={color} />
      ))}
    </Svg>
  );
}
