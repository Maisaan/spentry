import { Host, Toggle } from '@expo/ui/swift-ui';
import { disabled, labelsHidden } from '@expo/ui/swift-ui/modifiers';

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
