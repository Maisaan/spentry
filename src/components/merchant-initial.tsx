import { StyleSheet, Text, View } from 'react-native';

import { colors } from '@/constants/colors';

export function MerchantInitial({ merchant, size = 34 }: { merchant: string; size?: number }) {
  const initial = merchant.match(/[\p{L}\p{N}]/u)?.[0].toUpperCase() ?? '•';

  return (
    <View style={[styles.circle, { width: size, height: size, borderRadius: size / 2 }]}>
      <Text style={[styles.initial, { fontSize: size * 0.42 }]}>{initial}</Text>
    </View>
  );
}

const styles = StyleSheet.create({
  circle: { alignItems: 'center', justifyContent: 'center', backgroundColor: colors.fill },
  initial: { fontWeight: '600', color: colors.secondaryLabel },
});
