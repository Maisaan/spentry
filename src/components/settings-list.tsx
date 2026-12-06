import { SymbolView } from 'expo-symbols';
import { Children, type ReactNode } from 'react';
import { PlatformColor, Pressable, StyleSheet, Text, View } from 'react-native';

import { colors } from '@/constants/colors';

import { IconsaxIcon } from './iconsax-icon';
import type { IconsaxIconName } from './iconsax-bulk-paths';

const TILE_COLORS = {
  green: PlatformColor('systemGreen'),
  blue: PlatformColor('systemBlue'),
  teal: PlatformColor('systemTeal'),
  gray: PlatformColor('systemGray'),
};

const TILE_SIZE = 29;
const ROW_INSET = 14;

type SettingsSectionProps = {
  title?: string;
  footer?: string;
  isFooterError?: boolean;
  children: ReactNode;
};

export function SettingsSection({ title, footer, isFooterError = false, children }: SettingsSectionProps) {
  const rows = Children.toArray(children);
  return (
    <View style={styles.section}>
      {title && <Text style={styles.sectionTitle}>{title.toUpperCase()}</Text>}
      <View style={styles.group}>
        {rows.map((row, index) => (
          <View key={index}>
            {index > 0 && <View style={styles.divider} />}
            {row}
          </View>
        ))}
      </View>
      {footer && <Text style={[styles.footer, isFooterError && styles.error]}>{footer}</Text>}
    </View>
  );
}

type SettingsRowProps = {
  label: string;
  icon?: IconsaxIconName;
  iconColor?: keyof typeof TILE_COLORS;
  value?: string;
  onPress?: () => void;
  isDisabled?: boolean;
  role?: 'action' | 'destructive';
  control?: ReactNode;
};

export function SettingsRow({
  label,
  icon,
  iconColor = 'gray',
  value,
  onPress,
  isDisabled = false,
  role,
  control,
}: SettingsRowProps) {
  const isNavigation = onPress !== undefined && role === undefined;
  const content = (
    <>
      {icon && (
        <View style={[styles.tile, { backgroundColor: TILE_COLORS[iconColor] }]}>
          <IconsaxIcon name={icon} size={19} color="white" />
        </View>
      )}
      <Text
        style={[
          styles.label,
          control === undefined && styles.grow,
          role === 'action' && styles.actionLabel,
          role === 'destructive' && styles.error,
          isDisabled && styles.disabled,
        ]}
        numberOfLines={1}>
        {label}
      </Text>
      {control}
      {value !== undefined && (
        <Text style={styles.value} numberOfLines={1}>
          {value}
        </Text>
      )}
      {isNavigation && <SymbolView name="chevron.right" size={13} weight="semibold" tintColor={colors.tertiaryLabel} />}
    </>
  );

  if (!onPress) return <View style={styles.row}>{content}</View>;
  return (
    <Pressable
      onPress={onPress}
      disabled={isDisabled}
      accessibilityRole="button"
      style={({ pressed }) => [styles.row, pressed && styles.pressed]}>
      {content}
    </Pressable>
  );
}

const styles = StyleSheet.create({
  section: { marginBottom: 32 },
  sectionTitle: {
    fontSize: 13,
    color: colors.secondaryLabel,
    marginLeft: ROW_INSET + 4,
    marginBottom: 7,
  },
  group: {
    borderRadius: 26,
    borderCurve: 'continuous',
    backgroundColor: colors.groupedFill,
    overflow: 'hidden',
  },
  divider: {
    height: StyleSheet.hairlineWidth,
    backgroundColor: colors.separator,
    marginLeft: ROW_INSET + TILE_SIZE + 12,
  },
  row: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 12,
    minHeight: 52,
    paddingHorizontal: ROW_INSET,
  },
  pressed: { backgroundColor: colors.fill },
  tile: {
    width: TILE_SIZE,
    height: TILE_SIZE,
    borderRadius: 7,
    borderCurve: 'continuous',
    alignItems: 'center',
    justifyContent: 'center',
  },
  label: { fontSize: 17, color: colors.label },
  grow: { flex: 1 },
  actionLabel: { color: colors.tint },
  value: { fontSize: 17, color: colors.secondaryLabel, flexShrink: 1 },
  disabled: { opacity: 0.4 },
  footer: {
    fontSize: 13,
    lineHeight: 18,
    color: colors.secondaryLabel,
    marginTop: 7,
    marginHorizontal: ROW_INSET + 4,
  },
  error: { color: colors.destructive },
});
