import { Button, Host, Image, Label, Text } from '@expo/ui/swift-ui';
import { buttonStyle, controlSize, disabled, frame, tint } from '@expo/ui/swift-ui/modifiers';
import { StyleSheet } from 'react-native';

import { iconsaxAssetName, type IconsaxSymbol } from './iconsax-symbol';

type GlassButtonProps = {
  label: string;
  onPress: () => void;
  role?: 'destructive' | 'cancel';
  prominent?: boolean;
  fullWidth?: boolean;
  size?: 'small' | 'regular' | 'large';
  isDisabled?: boolean;
  icon?: IconsaxSymbol;
};

export function GlassButton({
  label,
  onPress,
  role,
  prominent = false,
  fullWidth = false,
  size = fullWidth ? 'large' : 'regular',
  isDisabled = false,
  icon,
}: GlassButtonProps) {
  const labelModifiers = fullWidth ? [frame({ maxWidth: Infinity })] : [];

  return (
    <Host matchContents={fullWidth ? { vertical: true } : true} style={fullWidth && styles.fullWidth}>
      <Button
        onPress={onPress}
        role={role}
        modifiers={[
          buttonStyle(prominent ? 'glassProminent' : 'glass'),
          controlSize(size),
          disabled(isDisabled),
          ...(role === 'destructive' ? [tint('red')] : []),
        ]}>
        {icon ? (
          <Label title={label} icon={<Image assetName={iconsaxAssetName(icon)} />} modifiers={labelModifiers} />
        ) : (
          <Text modifiers={labelModifiers}>{label}</Text>
        )}
      </Button>
    </Host>
  );
}

const styles = StyleSheet.create({
  fullWidth: { alignSelf: 'stretch' },
});
