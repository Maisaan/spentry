import { router } from 'expo-router';
import { useSQLiteContext } from 'expo-sqlite';
import { useState, useTransition } from 'react';
import { Alert, ScrollView, StyleSheet, TextInput } from 'react-native';

import { NativeSwitch } from '@/components/native-switch';
import { SettingsRow, SettingsSection } from '@/components/settings-list';
import { colors } from '@/constants/colors';
import { exportDatabase } from '@/db/database-copies';
import { useDatabaseQuery } from '@/db/use-database-query';
import { describeError } from '@/describe-error';
import { startRequiringFaceId, stopRequiringFaceId } from '@/lock/app-lock';
import { getUsdRate, setConvertsUsd, setUsdRate, useConvertsUsd } from '@/settings/conversion-rates';
import { useIsFaceIdRequired } from '@/settings/face-id-requirement';
import { listCaptureRuns } from '@/sms/capture-run-log';
import { dayTitle, maldivesIsoTimestamp, maldivesToday } from '@/transactions/calendar';
import { HOME_CURRENCY, parseConversionRate } from '@/transactions/money';

async function loadLastCaptureTime(): Promise<string> {
  const runs = await listCaptureRuns();
  if (runs.length === 0) return 'None yet';
  const lastRun = maldivesIsoTimestamp(new Date(Math.max(...runs.map((run) => run.startedAt))));
  return `${dayTitle(lastRun.slice(0, 10), maldivesToday(new Date()))} ${lastRun.slice(11, 16)}`;
}

export default function SettingsScreen() {
  const lastCapture = useDatabaseQuery(loadLastCaptureTime);

  return (
    <ScrollView
      contentInsetAdjustmentBehavior="automatic"
      contentContainerStyle={styles.content}
      keyboardDismissMode="interactive"
      keyboardShouldPersistTaps="handled">
      <SettingsSection title="SMS logging">
        <SettingsRow icon="sms" iconColor="green" label="Shortcuts Automation" onPress={() => router.push('/setup')} />
        <SettingsRow
          icon="clipboardText"
          iconColor="blue"
          label="Capture Log"
          value={lastCapture.status === 'ready' ? lastCapture.data : undefined}
          onPress={() => router.push('/capture-log')}
        />
      </SettingsSection>
      <CurrencySection />
      <PrivacySection />
      <DataSection />
    </ScrollView>
  );
}

function CurrencySection() {
  const convertsUsd = useConvertsUsd();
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
    <SettingsSection title="Currency" footer={isInvalid ? 'Enter a number like 15.42.' : undefined} isFooterError>
      <SettingsRow
        icon="dollarCircle"
        iconColor="green"
        label={`Convert USD to ${HOME_CURRENCY}`}
        control={
          <NativeSwitch label={`Convert USD to ${HOME_CURRENCY}`} value={convertsUsd} onValueChange={setConvertsUsd} />
        }
      />
      {convertsUsd && (
        <SettingsRow
          icon="arrowSwapHorizontal"
          iconColor="teal"
          label="1 USD"
          control={
            <TextInput
              style={styles.rateInput}
              value={rateText}
              onChangeText={changeRate}
              placeholder="Not set"
              placeholderTextColor={colors.secondaryLabel}
              keyboardType="decimal-pad"
              accessibilityLabel={`${HOME_CURRENCY} per US dollar`}
            />
          }
          value={HOME_CURRENCY}
        />
      )}
    </SettingsSection>
  );
}

function PrivacySection() {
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
    <SettingsSection
      title="Privacy"
      footer={hasNoPasscode ? 'This iPhone has no passcode. Set one in iOS Settings to lock Spentry.' : undefined}
      isFooterError>
      <SettingsRow
        icon="lock"
        iconColor="gray"
        label="Require Face ID"
        control={
          <NativeSwitch
            label="Require Face ID"
            value={isFaceIdRequired}
            onValueChange={changeFaceIdRequirement}
            isDisabled={isConfirmingFaceId}
          />
        }
      />
    </SettingsSection>
  );
}

function DataSection() {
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

  return (
    <SettingsSection title="Data">
      <SettingsRow
        icon="export"
        iconColor="gray"
        label="Export Database"
        role="action"
        onPress={exportCopy}
        isDisabled={isExporting}
      />
    </SettingsSection>
  );
}

const styles = StyleSheet.create({
  content: { paddingHorizontal: 16, paddingTop: 8, paddingBottom: 40 },
  rateInput: {
    flex: 1,
    fontSize: 17,
    color: colors.label,
    textAlign: 'right',
    paddingVertical: 12,
  },
});
