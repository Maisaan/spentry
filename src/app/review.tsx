import * as Clipboard from 'expo-clipboard';
import { useSQLiteContext } from 'expo-sqlite';
import { useState } from 'react';
import { Alert, SectionList, StyleSheet, Text, TextInput, View } from 'react-native';
import { KeyboardAwareScrollView, KeyboardToolbar } from 'react-native-keyboard-controller';

import { GlassButton } from '@/components/glass-button';
import { colors } from '@/constants/colors';
import { deleteUnrecognizedSms, listUnrecognizedSms, logTransfer, type UnrecognizedSms } from '@/db/sms-store';
import { useDatabaseQuery } from '@/db/use-database-query';
import { describeError } from '@/describe-error';
import { parseAmount } from '@/transactions/transfer-reply';

// Room for the keyboard toolbar plus a little space above it.
const KEYBOARD_GAP = 60;

const receivedFormat = new Intl.DateTimeFormat('en-GB', { dateStyle: 'medium', timeStyle: 'short' });

export default function ReviewScreen() {
  const messages = useDatabaseQuery(listUnrecognizedSms);

  if (messages.status === 'loading') return null;
  if (messages.status === 'error') {
    return <Text style={[styles.empty, styles.error]}>Couldn&apos;t load messages: {messages.message}</Text>;
  }

  const possibleTransfers = messages.data.filter((sms) => sms.possibleTransferBank);
  const unreadable = messages.data.filter((sms) => !sms.possibleTransferBank);
  const sections = [
    {
      key: 'transfers',
      title: 'Possible transfers',
      intro: 'BML sends a one-time password for every transfer, but not the amount. Log it, or dismiss it if it was a login.',
      data: possibleTransfers,
    },
    {
      key: 'unreadable',
      title: 'Unreadable SMS',
      intro: 'These didn’t match a BML or MIB purchase. If a real purchase shows up here, the bank changed its SMS format.',
      data: unreadable,
    },
  ].filter((section) => section.data.length > 0);

  return (
    <>
      <SectionList
        sections={sections}
        keyExtractor={(sms) => String(sms.id)}
        contentInsetAdjustmentBehavior="automatic"
        contentContainerStyle={styles.content}
        stickySectionHeadersEnabled={false}
        keyboardDismissMode="interactive"
        keyboardShouldPersistTaps="handled"
        renderScrollComponent={(props) => <KeyboardAwareScrollView {...props} bottomOffset={KEYBOARD_GAP} />}
        renderSectionHeader={({ section }) => (
          <View style={styles.sectionHeader}>
            <Text style={styles.sectionTitle}>{section.title}</Text>
            <Text style={styles.intro}>{section.intro}</Text>
          </View>
        )}
        renderItem={({ item, section }) =>
          section.key === 'transfers' ? <PossibleTransferCard sms={item} /> : <UnreadableSmsCard sms={item} />
        }
        ItemSeparatorComponent={CardGap}
        ListEmptyComponent={<Text style={styles.empty}>Nothing to review.</Text>}
      />
      <KeyboardToolbar />
    </>
  );
}

function PossibleTransferCard({ sms }: { sms: UnrecognizedSms }) {
  const db = useSQLiteContext();
  const [recipient, setRecipient] = useState('');
  const [amountText, setAmountText] = useState('');
  const amount = parseAmount(amountText);
  const canSave = recipient.trim() !== '' && amount !== null;

  const save = () => {
    if (!amount) return;
    logTransfer(db, sms.id, { recipient: recipient.trim(), ...amount }).catch((error: unknown) =>
      Alert.alert('Couldn’t log the transfer', describeError(error)),
    );
  };

  return (
    <View style={styles.card}>
      <Text style={styles.meta}>
        {sms.possibleTransferBank} one-time password · {receivedFormat.format(new Date(sms.receivedAt))}
      </Text>
      <View style={styles.fields}>
        <TextInput
          style={styles.input}
          placeholder="Paid to"
          placeholderTextColor={colors.secondaryLabel}
          value={recipient}
          onChangeText={setRecipient}
          autoCapitalize="words"
          returnKeyType="next"
        />
        <TextInput
          style={styles.input}
          placeholder="Amount (MVR)"
          placeholderTextColor={colors.secondaryLabel}
          value={amountText}
          onChangeText={setAmountText}
          keyboardType="decimal-pad"
        />
      </View>
      <View style={styles.actions}>
        <SecondaryButton label="Not a transfer" onPress={() => dismiss(db, sms)} />
        <View style={styles.action}>
          <GlassButton label="Save" onPress={save} isDisabled={!canSave} prominent fullWidth />
        </View>
      </View>
    </View>
  );
}

function UnreadableSmsCard({ sms }: { sms: UnrecognizedSms }) {
  const db = useSQLiteContext();
  // Bank SMS can carry one-time codes; this keeps them out of Android's clipboard previews.
  const copy = () => Clipboard.setStringAsync(sms.body, { android: { isSensitive: true } });

  return (
    <View style={styles.card}>
      <Text style={styles.meta}>{receivedFormat.format(new Date(sms.receivedAt))}</Text>
      <Text style={styles.body} selectable>
        {sms.body}
      </Text>
      <View style={styles.actions}>
        <SecondaryButton label="Copy" onPress={copy} />
        <SecondaryButton label="Dismiss" onPress={() => dismiss(db, sms)} />
      </View>
    </View>
  );
}

function SecondaryButton({ label, onPress }: { label: string; onPress: () => void }) {
  return (
    <View style={styles.action}>
      <GlassButton label={label} onPress={onPress} fullWidth />
    </View>
  );
}

function CardGap() {
  return <View style={styles.cardGap} />;
}

function dismiss(db: ReturnType<typeof useSQLiteContext>, sms: UnrecognizedSms) {
  deleteUnrecognizedSms(db, sms.id).catch((error: unknown) =>
    Alert.alert('Couldn’t dismiss the SMS', describeError(error)),
  );
}

const styles = StyleSheet.create({
  content: { paddingHorizontal: 20, paddingBottom: 32 },
  sectionHeader: { paddingTop: 12, paddingBottom: 10, gap: 4 },
  sectionTitle: { fontSize: 20, fontWeight: '600', color: colors.label },
  intro: { fontSize: 15, lineHeight: 21, color: colors.secondaryLabel },
  error: { color: colors.destructive },
  empty: { padding: 32, textAlign: 'center', fontSize: 15, color: colors.secondaryLabel },
  card: { borderRadius: 14, padding: 14, gap: 8, backgroundColor: colors.groupedFill },
  cardGap: { height: 12 },
  meta: { fontSize: 13, color: colors.secondaryLabel },
  body: { fontSize: 16, lineHeight: 22, color: colors.label },
  fields: { gap: 8, marginTop: 4 },
  input: {
    borderRadius: 10,
    paddingHorizontal: 12,
    paddingVertical: 11,
    fontSize: 16,
    color: colors.label,
    backgroundColor: colors.background,
  },
  actions: { flexDirection: 'row', gap: 8, marginTop: 6 },
  action: { flex: 1 },
});
