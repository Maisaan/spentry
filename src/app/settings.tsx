import { useState } from 'react';
import { ScrollView, StyleSheet, Text, TextInput, View } from 'react-native';

import { colors } from '@/constants/colors';
import { getUsdRate, setUsdRate } from '@/settings/conversion-rates';
import { HOME_CURRENCY, parseConversionRate } from '@/transactions/money';

export default function SettingsScreen() {
  const [rateText, setRateText] = useState(() => {
    const rate = getUsdRate();
    return rate === null ? '' : String(rate);
  });
  const isInvalid = rateText.trim() !== '' && parseConversionRate(rateText) === null;

  const changeRate = (text: string) => {
    setRateText(text);
    if (text.trim() === '') setUsdRate(null);
    else {
      const rate = parseConversionRate(text);
      if (rate !== null) setUsdRate(rate);
    }
  };

  return (
    <ScrollView
      contentInsetAdjustmentBehavior="automatic"
      contentContainerStyle={styles.content}
      keyboardDismissMode="interactive"
      keyboardShouldPersistTaps="handled">
      <Text style={styles.sectionTitle}>Currency conversion</Text>
      <View style={styles.group}>
        <View style={styles.field}>
          <Text style={styles.label}>1 USD</Text>
          <TextInput
            style={styles.input}
            value={rateText}
            onChangeText={changeRate}
            placeholder="Not set"
            placeholderTextColor={colors.secondaryLabel}
            keyboardType="decimal-pad"
            accessibilityLabel={`${HOME_CURRENCY} per US dollar`}
          />
          <Text style={styles.unit}>{HOME_CURRENCY}</Text>
        </View>
      </View>
      <Text style={[styles.footnote, isInvalid && styles.error]}>
        {isInvalid
          ? 'Enter a number like 15.42.'
          : `USD spending is converted at this rate and added to your ${HOME_CURRENCY} totals. Leave it empty to keep USD separate.`}
      </Text>
    </ScrollView>
  );
}

const styles = StyleSheet.create({
  content: { paddingHorizontal: 20, paddingTop: 8, paddingBottom: 40 },
  sectionTitle: { fontSize: 13, fontWeight: '600', color: colors.secondaryLabel, marginLeft: 4, marginBottom: 8 },
  group: { borderRadius: 12, backgroundColor: colors.groupedFill, paddingHorizontal: 14 },
  field: { flexDirection: 'row', alignItems: 'center', gap: 8, minHeight: 46 },
  label: { fontSize: 16, color: colors.label },
  input: { flex: 1, fontSize: 16, color: colors.label, textAlign: 'right', paddingVertical: 12 },
  unit: { fontSize: 16, color: colors.secondaryLabel },
  footnote: { fontSize: 13, lineHeight: 18, color: colors.secondaryLabel, marginTop: 8, marginHorizontal: 4 },
  error: { color: colors.destructive },
});
