import { DynamicColorIOS, PlatformColor } from 'react-native';

export const colors = {
  label: PlatformColor('label'),
  secondaryLabel: PlatformColor('secondaryLabel'),
  separator: PlatformColor('separator'),
  background: PlatformColor('systemBackground'),
  fill: PlatformColor('tertiarySystemFill'),
  groupedFill: PlatformColor('secondarySystemBackground'),
  warning: PlatformColor('systemOrange'),
  warningSurface: DynamicColorIOS({ light: '#FFF4E0', dark: '#2B2010' }),
  warningOnSurface: DynamicColorIOS({ light: '#A15C00', dark: '#FFB340' }),
  destructive: PlatformColor('systemRed'),
  tint: PlatformColor('link'),
  accent: PlatformColor('systemBlue'),
};
