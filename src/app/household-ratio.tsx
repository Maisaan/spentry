import { router } from 'expo-router';
import { useSQLiteContext } from 'expo-sqlite';
import { useState, useTransition } from 'react';
import { Alert, Text, TextInput, View } from 'react-native';

import { GlassButton } from '@/components/glass-button';
import { getHousehold, saveRatio, type Household } from '@/db/household-store';
import { useDatabaseQuery } from '@/db/use-database-query';
import { describeError } from '@/describe-error';
import { formatPercent, parsePercent } from '@/household/ratio-text';
import { sheetStyles as styles } from '@/household/sheet-styles';
import { FULL_RATIO } from '@/household/split';

export default function HouseholdRatioScreen() {
  const household = useDatabaseQuery(getHousehold);
  if (household.status === 'loading') return null;
  if (household.status === 'error') return <Text style={styles.message}>{household.message}</Text>;
  if (!household.data) return <Text style={styles.message}>You’re not in a household.</Text>;
  return <RatioForm household={household.data} />;
}

function RatioForm({ household }: { household: Household }) {
  const db = useSQLiteContext();
  const members = household.members.filter((m) => m.isActive);
  const [texts, setTexts] = useState(() =>
    Object.fromEntries(members.map((m) => [m.memberId, formatPercent(household.ratio[m.memberId] ?? 0)])),
  );
  const [isSaving, startSaving] = useTransition();
  const parsed = members.map((m) => [m.memberId, parsePercent(texts[m.memberId] ?? '')] as const);
  const total = parsed.reduce((sum, [, basisPoints]) => sum + (basisPoints ?? 0), 0);
  const isValid = parsed.every(([, basisPoints]) => basisPoints !== null) && total === FULL_RATIO;
  const canSave = household.isHead && isValid && !isSaving;

  const save = () => {
    if (!canSave) return;
    startSaving(async () => {
      try {
        await saveRatio(db, Object.fromEntries(parsed.map(([id, basisPoints]) => [id, basisPoints ?? 0])));
        router.back();
      } catch (error) {
        Alert.alert('Couldn’t save the split', describeError(error));
      }
    });
  };

  return (
    <View style={styles.sheet}>
      <View style={styles.topBar}>
        <GlassButton label={household.isHead ? 'Cancel' : 'Done'} onPress={() => router.back()} />
        <Text style={styles.title}>Split</Text>
        {household.isHead ? <GlassButton label="Save" onPress={save} isDisabled={!canSave} prominent /> : <View />}
      </View>
      <View style={styles.group}>
        {members.map((member, index) => (
          <View key={member.memberId} style={[styles.field, index > 0 && styles.divider]}>
            <Text style={styles.label}>
              {member.memberId === household.myMemberId ? 'You' : member.displayName || 'Member'}
            </Text>
            <TextInput
              style={styles.input}
              value={texts[member.memberId]}
              onChangeText={(text) => setTexts((current) => ({ ...current, [member.memberId]: text }))}
              editable={household.isHead}
              keyboardType="decimal-pad"
              selectTextOnFocus
            />
            <Text style={styles.unit}>%</Text>
          </View>
        ))}
      </View>
      <Text style={[styles.footnote, household.isHead && !isValid && styles.error]}>
        {!household.isHead
          ? 'Only the head of the household changes the split.'
          : isValid
            ? 'Applies to expenses shared from now on. Ones already shared keep their split.'
            : `Adds up to ${formatPercent(total)}%. It has to be 100%.`}
      </Text>
    </View>
  );
}
