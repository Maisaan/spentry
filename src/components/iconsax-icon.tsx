import type { ColorValue } from 'react-native';
import Svg, { Path } from 'react-native-svg';

import { ICONSAX_BULK, type IconsaxIconName } from './iconsax-bulk-paths';
import { ICONSAX_OUTLINE } from './iconsax-outline-paths';
import { ICONSAX_TILE, type IconsaxTileIconName } from './iconsax-tile-paths';

type DrawnIconName = IconsaxIconName | keyof typeof ICONSAX_OUTLINE;

type IconsaxPaths = readonly { d: string; opacity?: number }[];
type IconProps<Name> = { name: Name; size: number; color: ColorValue };

const ICONSAX_PATHS: Record<DrawnIconName, IconsaxPaths> = {
  ...ICONSAX_BULK,
  ...ICONSAX_OUTLINE,
};

export function IconsaxIcon({ name, size, color }: IconProps<DrawnIconName>) {
  return <IconsaxSvg paths={ICONSAX_PATHS[name]} size={size} color={color} />;
}

export function IconsaxTileIcon({ name, size, color }: IconProps<IconsaxTileIconName>) {
  return <IconsaxSvg paths={ICONSAX_TILE[name]} size={size} color={color} />;
}

function IconsaxSvg({ paths, size, color }: { paths: IconsaxPaths; size: number; color: ColorValue }) {
  return (
    <Svg width={size} height={size} viewBox="0 0 24 24" fill="none">
      {paths.map((path) => (
        <Path key={path.d} d={path.d} opacity={path.opacity} fill={color} />
      ))}
    </Svg>
  );
}
