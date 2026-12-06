import { DynamicColorIOS, PlatformColor } from 'react-native';

export const colors = {
  label: PlatformColor('label'),
  secondaryLabel: PlatformColor('secondaryLabel'),
  tertiaryLabel: PlatformColor('tertiaryLabel'),
  separator: PlatformColor('separator'),
  background: PlatformColor('systemBackground'),
  fill: PlatformColor('tertiarySystemFill'),
  groupedFill: PlatformColor('secondarySystemBackground'),
  warning: PlatformColor('systemOrange'),
  success: PlatformColor('systemGreen'),
  successSurface: DynamicColorIOS({ light: '#E3F7E8', dark: '#0F2A18' }),
  successOnSurface: DynamicColorIOS({ light: '#1E7A36', dark: '#30D158' }),
  warningSurface: DynamicColorIOS({ light: '#FFF4E0', dark: '#2B2010' }),
  warningOnSurface: DynamicColorIOS({ light: '#A15C00', dark: '#FFB340' }),
  destructive: PlatformColor('systemRed'),
  tint: PlatformColor('link'),
  accent: PlatformColor('systemBlue'),
};

/** For SVG icons, which take a plain hex string rather than a platform color. */
export const iconHex = {
  repaid: { light: '#248A3D', dark: '#30D158' },
  tint: { light: '#007AFF', dark: '#0A84FF' },
};
