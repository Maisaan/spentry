import { Button, Host, Label, Text, type ButtonProps } from '@expo/ui/swift-ui';
import { buttonStyle, controlSize, disabled, frame, tint } from '@expo/ui/swift-ui/modifiers';
import { StyleSheet } from 'react-native';

type GlassButtonProps = {
  label: string;
  onPress: () => void;
  role?: 'destructive' | 'cancel';
  prominent?: boolean;
  fullWidth?: boolean;
  size?: 'small' | 'regular' | 'large';
  isDisabled?: boolean;
  systemImage?: ButtonProps['systemImage'];
};

export function GlassButton({
  label,
  onPress,
  role,
  prominent = false,
  fullWidth = false,
  size = fullWidth ? 'large' : 'regular',
  isDisabled = false,
  systemImage,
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
        {systemImage ? (
          <Label title={label} systemImage={systemImage} modifiers={labelModifiers} />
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
