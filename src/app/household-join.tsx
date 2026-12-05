import { router } from 'expo-router';
import { useState, useTransition } from 'react';
import { Alert, Text, TextInput, View } from 'react-native';

import { GlassButton } from '@/components/glass-button';
import { colors } from '@/constants/colors';
import { describeError } from '@/describe-error';
import { useHouseholdActions } from '@/household/household-provider';
import { sheetStyles as styles } from '@/household/sheet-styles';

export default function JoinHouseholdScreen() {
  const actions = useHouseholdActions();
  const [myName, setMyName] = useState('');
  const [isJoining, startJoining] = useTransition();
  const { invite } = actions;
  const canJoin = myName.trim() !== '' && invite !== null && !isJoining;

  const join = () => {
    if (!canJoin) return;
    startJoining(async () => {
      try {
        await actions.join(myName);
        router.back();
      } catch (error) {
        Alert.alert('Couldn’t join', describeError(error));
      }
    });
  };
  const decline = () => {
    actions.declineInvite().finally(() => router.back());
  };

  if (!invite) return <Text style={styles.message}>That invite is no longer waiting.</Text>;

  return (
    <View style={styles.sheet}>
      <View style={styles.topBar}>
        <GlassButton label="Decline" onPress={decline} />
        <Text style={styles.title}>Join {invite.householdName}</Text>
        <GlassButton label="Join" onPress={join} isDisabled={!canJoin} prominent />
      </View>
      <View style={styles.group}>
        <View style={styles.field}>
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
            onSubmitEditing={join}
          />
        </View>
      </View>
      <Text style={styles.footnote}>
        {invite.ownerName ? `${invite.ownerName} invited you. ` : ''}
        From now on, transactions you log are visible to the household as yours, unless you hide them. Anything older
        stays private, and you choose what to split.
      </Text>
    </View>
  );
}
