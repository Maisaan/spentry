import Svg, { Path } from 'react-native-svg';

import { ICONSAX_BULK, type IconsaxIconName } from './iconsax-bulk-paths';

export function IconsaxIcon({ name, size, color }: { name: IconsaxIconName; size: number; color: string }) {
  return (
    <Svg width={size} height={size} viewBox="0 0 24 24" fill="none">
      {ICONSAX_BULK[name].map((path) => (
        <Path key={path.d} d={path.d} opacity={'opacity' in path ? path.opacity : undefined} fill={color} />
      ))}
    </Svg>
  );
}
