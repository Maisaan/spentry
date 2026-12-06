import { router } from 'expo-router';
import { useSQLiteContext } from 'expo-sqlite';
import { SymbolView } from 'expo-symbols';
import { useState } from 'react';
import { Alert, Pressable, StyleSheet, Text, TextInput, View } from 'react-native';

import { colors } from '@/constants/colors';
import { getHousehold, setMyDisplayName, type Household } from '@/db/household-store';
import { useDatabaseQuery } from '@/db/use-database-query';
import { describeError } from '@/describe-error';
import { useHouseholdActions } from '@/household/household-provider';
import { describeRatio } from '@/household/ratio-text';

import { GlassButton } from './glass-button';

export const HOUSEHOLD_PITCH =
  'Share spending with a partner or housemates through iCloud. They see the transactions you log from then on, as yours; anything older stays private. You choose what to split.';

export function HouseholdSettings() {
  const actions = useHouseholdActions();
  const household = useDatabaseQuery(getHousehold);
  if (!actions.isAvailable || household.status !== 'ready') return null;

  return (
    <>
      <Text style={[styles.sectionTitle, styles.followingSection]}>Household</Text>
      {household.data ? (
        <Membership household={household.data} />
      ) : (
        <>
          <GlassButton label="Create Household" onPress={() => router.push('/household-create')} fullWidth />
          <Text style={styles.footnote}>{HOUSEHOLD_PITCH}</Text>
        </>
      )}
      {actions.problem && <Text style={[styles.footnote, styles.error]}>Household sync: {actions.problem}</Text>}
    </>
  );
}

function Membership({ household }: { household: Household }) {
  const db = useSQLiteContext();
  const actions = useHouseholdActions();
  const me = household.members.find((m) => m.memberId === household.myMemberId);
  const [name, setName] = useState(me?.displayName ?? '');
  const activeMembers = household.members.filter((m) => m.isActive);

  const saveName = () => {
    if (name.trim() === (me?.displayName ?? '')) return;
    setMyDisplayName(db, name).catch((error: unknown) => Alert.alert('Couldn’t save your name', describeError(error)));
  };

  const fail = (title: string) => (error: unknown) => Alert.alert(title, describeError(error));
  const confirmLeave = () =>
    Alert.alert(
      household.isHead ? 'Delete the household?' : 'Leave the household?',
      household.isHead
        ? 'It ends for everyone, and what they shared disappears from their phones. Your own transactions stay here.'
        : 'What others shared disappears from this phone. Your own transactions stay here.',
      [
        { text: 'Cancel', style: 'cancel' },
        {
          text: household.isHead ? 'Delete' : 'Leave',
          style: 'destructive',
          onPress: () => actions.leave().catch(fail('Couldn’t leave')),
        },
      ],
    );

  return (
    <>
      <View style={styles.group}>
        <Pressable onPress={() => router.push('/household')} accessibilityRole="button" style={styles.field}>
          <Text style={[styles.label, styles.grow]}>{household.name}</Text>
          <Text style={styles.value}>
            {activeMembers.length} {activeMembers.length === 1 ? 'person' : 'people'}
          </Text>
          <SymbolView name="chevron.right" size={12} weight="semibold" tintColor="gray" />
        </Pressable>
        <View style={[styles.field, styles.divider]}>
          <Text style={styles.label}>Your name</Text>
          <TextInput
            style={styles.input}
            value={name}
            onChangeText={setName}
            onEndEditing={saveName}
            placeholder="Required"
            placeholderTextColor={colors.secondaryLabel}
            autoCapitalize="words"
            returnKeyType="done"
          />
        </View>
        <Pressable
          onPress={() => router.push('/household-ratio')}
          accessibilityRole="button"
          style={[styles.field, styles.divider]}>
          <Text style={[styles.label, styles.grow]}>Split</Text>
          <Text style={styles.value}>{describeRatio(household)}</Text>
          <SymbolView name="chevron.right" size={12} weight="semibold" tintColor="gray" />
        </Pressable>
      </View>
      <View style={styles.buttons}>
        {household.isHead && (
          <GlassButton
            label="Invite or Manage People"
            onPress={() => actions.manageMembers().catch(fail('Couldn’t open sharing'))}
            fullWidth
          />
        )}
        <GlassButton
          label={household.isHead ? 'Delete Household' : 'Leave Household'}
          onPress={confirmLeave}
          role="destructive"
          fullWidth
        />
      </View>
      <Text style={styles.footnote}>
        {household.activatedAt
          ? 'New transactions are visible to the household unless you hide them. Older ones stay private.'
          : 'Invite someone to start. Until they join, nothing is shared.'}
      </Text>
    </>
  );
}

const styles = StyleSheet.create({
  sectionTitle: { fontSize: 13, fontWeight: '600', color: colors.secondaryLabel, marginLeft: 4, marginBottom: 8 },
  followingSection: { marginTop: 28 },
  group: { borderRadius: 12, backgroundColor: colors.groupedFill, paddingLeft: 14 },
  field: { flexDirection: 'row', alignItems: 'center', gap: 8, minHeight: 46, paddingRight: 14 },
  divider: { borderTopWidth: StyleSheet.hairlineWidth, borderTopColor: colors.separator },
  label: { fontSize: 16, color: colors.label },
  grow: { flex: 1 },
  value: { fontSize: 16, color: colors.secondaryLabel },
  input: { flex: 1, fontSize: 16, color: colors.label, textAlign: 'right', paddingVertical: 12 },
  buttons: { gap: 10, marginTop: 12 },
  footnote: { fontSize: 13, lineHeight: 18, color: colors.secondaryLabel, marginTop: 8, marginHorizontal: 4 },
  error: { color: colors.destructive },
});
