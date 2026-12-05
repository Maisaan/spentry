import { useSQLiteContext } from 'expo-sqlite';
import { useState, useTransition } from 'react';
import { Alert, ScrollView, StyleSheet, Text, TextInput, View } from 'react-native';

import { GlassButton } from '@/components/glass-button';
import { HouseholdSettings } from '@/components/household-settings';
import { NativeSwitch } from '@/components/native-switch';
import { colors } from '@/constants/colors';
import { exportDatabase } from '@/db/database-copies';
import { describeError } from '@/describe-error';
import { startRequiringFaceId, stopRequiringFaceId } from '@/lock/app-lock';
import { getUsdRate, setUsdRate } from '@/settings/conversion-rates';
import { useIsFaceIdRequired } from '@/settings/face-id-requirement';
import { HOME_CURRENCY, parseConversionRate } from '@/transactions/money';

export default function SettingsScreen() {
  const db = useSQLiteContext();
  const [isExporting, startExporting] = useTransition();
  const exportCopy = () =>
    startExporting(async () => {
      try {
        await exportDatabase(db);
      } catch (error) {
        Alert.alert('Couldn’t export', describeError(error));
      }
    });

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

  const isFaceIdRequired = useIsFaceIdRequired();
  const [isConfirmingFaceId, setIsConfirmingFaceId] = useState(false);
  const [hasNoPasscode, setHasNoPasscode] = useState(false);

  const changeFaceIdRequirement = async (isRequired: boolean) => {
    setHasNoPasscode(false);
    if (!isRequired) {
      stopRequiringFaceId();
      return;
    }
    setIsConfirmingFaceId(true);
    try {
      setHasNoPasscode((await startRequiringFaceId()) === 'unprotected');
    } finally {
      setIsConfirmingFaceId(false);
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

      <Text style={[styles.sectionTitle, styles.followingSection]}>Privacy</Text>
      <View style={styles.group}>
        <View style={styles.field}>
          <Text style={[styles.label, styles.switchLabel]}>Require Face ID</Text>
          <NativeSwitch
            label="Require Face ID"
            value={isFaceIdRequired}
            onValueChange={changeFaceIdRequirement}
            isDisabled={isConfirmingFaceId}
          />
        </View>
      </View>
      <Text style={[styles.footnote, hasNoPasscode && styles.error]}>
        {hasNoPasscode
          ? 'This iPhone has no passcode. Set one in iOS Settings to lock Spentry.'
          : 'Spentry asks for Face ID or your passcode whenever you open it. Bank SMS are still logged while it is locked.'}
      </Text>

      <HouseholdSettings />

      <Text style={[styles.sectionTitle, styles.followingSection]}>Data</Text>
      <GlassButton label="Export Database" onPress={exportCopy} isDisabled={isExporting} fullWidth />
      <Text style={styles.footnote}>
        Your SMS and transactions stay on this iPhone, out of iCloud and computer backups; only what you make visible
        to a household syncs, encrypted, through iCloud. Export a copy to keep it safe. The copy isn’t encrypted, so
        store it somewhere private.
      </Text>
    </ScrollView>
  );
}

const styles = StyleSheet.create({
  content: { paddingHorizontal: 20, paddingTop: 8, paddingBottom: 40 },
  sectionTitle: { fontSize: 13, fontWeight: '600', color: colors.secondaryLabel, marginLeft: 4, marginBottom: 8 },
  group: { borderRadius: 12, backgroundColor: colors.groupedFill, paddingHorizontal: 14 },
  field: { flexDirection: 'row', alignItems: 'center', gap: 8, minHeight: 46 },
  followingSection: { marginTop: 28 },
  label: { fontSize: 16, color: colors.label },
  switchLabel: { flex: 1 },
  input: { flex: 1, fontSize: 16, color: colors.label, textAlign: 'right', paddingVertical: 12 },
  unit: { fontSize: 16, color: colors.secondaryLabel },
  footnote: { fontSize: 13, lineHeight: 18, color: colors.secondaryLabel, marginTop: 8, marginHorizontal: 4 },
  error: { color: colors.destructive },
});
