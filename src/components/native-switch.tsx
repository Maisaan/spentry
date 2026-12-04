import { Host, Toggle } from '@expo/ui/swift-ui';
import { disabled, labelsHidden } from '@expo/ui/swift-ui/modifiers';
import { StyleSheet, Text, View } from 'react-native';

import { colors } from '@/constants/colors';

type NativeSwitchProps = {
  label: string;
  value: boolean;
  onValueChange: (value: boolean) => void;
  isDisabled?: boolean;
};

export function NativeSwitch({ label, value, onValueChange, isDisabled = false }: NativeSwitchProps) {
  return (
    <Host matchContents>
      <Toggle
        isOn={value}
        onIsOnChange={onValueChange}
        label={label}
        modifiers={[labelsHidden(), disabled(isDisabled)]}
      />
    </Host>
  );
}

/** A labelled switch row inside a grouped list, below another row. */
export function SwitchRow({ label, value, onValueChange }: Omit<NativeSwitchProps, 'isDisabled'>) {
  return (
    <View style={styles.row}>
      <Text style={styles.label}>{label}</Text>
      <View style={styles.spacer} />
      <NativeSwitch label={label} value={value} onValueChange={onValueChange} />
    </View>
  );
}

const styles = StyleSheet.create({
  row: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 10,
    minHeight: 46,
    paddingRight: 14,
    borderTopWidth: StyleSheet.hairlineWidth,
    borderTopColor: colors.separator,
  },
  spacer: { flex: 1 },
  label: { fontSize: 16, color: colors.secondaryLabel },
});
