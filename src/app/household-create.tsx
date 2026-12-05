import { router } from 'expo-router';
import { useState, useTransition } from 'react';
import { Alert, Text, TextInput, View } from 'react-native';

import { GlassButton } from '@/components/glass-button';
import { colors } from '@/constants/colors';
import { describeError } from '@/describe-error';
import { useHouseholdActions } from '@/household/household-provider';
import { sheetStyles as styles } from '@/household/sheet-styles';

export default function CreateHouseholdScreen() {
  const actions = useHouseholdActions();
  const [name, setName] = useState('Home');
  const [myName, setMyName] = useState('');
  const [isCreating, startCreating] = useTransition();
  const canCreate = name.trim() !== '' && myName.trim() !== '' && !isCreating;

  const create = () => {
    if (!canCreate) return;
    startCreating(async () => {
      try {
        await actions.create(name, myName);
        router.back();
      } catch (error) {
        Alert.alert('Couldn’t create the household', describeError(error));
      }
    });
  };

  return (
    <View style={styles.sheet}>
      <View style={styles.topBar}>
        <GlassButton label="Cancel" onPress={() => router.back()} />
        <Text style={styles.title}>New Household</Text>
        <GlassButton label="Create" onPress={create} isDisabled={!canCreate} prominent />
      </View>
      <View style={styles.group}>
        <View style={styles.field}>
          <Text style={styles.label}>Name</Text>
          <TextInput
            style={styles.input}
            value={name}
            onChangeText={setName}
            autoCapitalize="words"
            returnKeyType="next"
            selectTextOnFocus
          />
        </View>
        <View style={[styles.field, styles.divider]}>
          <Text style={styles.label}>Your name</Text>
          <TextInput
            style={styles.input}
            value={myName}
            onChangeText={setMyName}
            placeholder="As others see you"
            placeholderTextColor={colors.secondaryLabel}
            autoCapitalize="words"
            autoFocus
            returnKeyType="done"
            onSubmitEditing={create}
          />
        </View>
      </View>
      <Text style={styles.footnote}>
        The household lives in your iCloud, end-to-end encrypted. You’re its head: you invite people and set how shared
        expenses split. Invite them from Settings once it’s made.
      </Text>
    </View>
  );
}
