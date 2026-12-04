import { DatePicker, Host } from '@expo/ui/swift-ui';
import { ClipboardPasteButton, isPasteButtonAvailable, type PasteEventPayload } from 'expo-clipboard';
import { router } from 'expo-router';
import { useSQLiteContext } from 'expo-sqlite';
import { useRef, useState } from 'react';
import { Alert, ScrollView, StyleSheet, Text, TextInput, View, type TextInputInstance } from 'react-native';

import { CategoryGrid } from '@/components/category-grid';
import { GlassButton } from '@/components/glass-button';
import { colors } from '@/constants/colors';
import { addCashTransaction, logPastedSms, type PastedSmsOutcome } from '@/db/sms-store';
import { describeError } from '@/describe-error';
import type { CategoryId } from '@/transactions/categories';
import { HOME_CURRENCY } from '@/transactions/money';
import { parseAmount } from '@/transactions/transfer-reply';

export default function AddCashScreen() {
  const db = useSQLiteContext();
  const [merchant, setMerchant] = useState('');
  const [amountText, setAmountText] = useState('');
  const [occurredAt, setOccurredAt] = useState(() => new Date());
  const [category, setCategory] = useState<CategoryId>('other');
  const amountInput = useRef<TextInputInstance>(null);
  const amount = parseAmount(amountText);
  const canSave = merchant.trim() !== '' && amount !== null;

  const save = () => {
    if (!amount) return;
    addCashTransaction(db, { merchant: merchant.trim(), ...amount, occurredAt, category })
      .then(() => router.back())
      .catch((error: unknown) => Alert.alert('Couldn’t add it', describeError(error)));
  };

  const logPastedBankSms = (paste: PasteEventPayload) => {
    if (paste.type !== 'text') return showPastedSmsOutcome('not-a-purchase');
    logPastedSms(db, paste.text, new Date())
      .then(showPastedSmsOutcome)
      .catch((error: unknown) => Alert.alert('Couldn’t log the SMS', describeError(error)));
  };

  return (
    <ScrollView
      contentContainerStyle={styles.sheet}
      keyboardDismissMode="interactive"
      keyboardShouldPersistTaps="handled"
      automaticallyAdjustKeyboardInsets>
      <View style={styles.topBar}>
        <GlassButton label="Cancel" onPress={() => router.back()} />
        <Text style={styles.title}>Cash spending</Text>
        <GlassButton label="Add" onPress={save} isDisabled={!canSave} prominent />
      </View>

      <View style={styles.group}>
        <View style={styles.field}>
          <Text style={styles.label}>Paid to</Text>
          <TextInput
            style={styles.input}
            value={merchant}
            onChangeText={setMerchant}
            placeholder="Shop or person"
            placeholderTextColor={colors.secondaryLabel}
            autoFocus
            autoCapitalize="words"
            returnKeyType="next"
            submitBehavior="submit"
            onSubmitEditing={() => amountInput.current?.focus()}
          />
        </View>
        <View style={[styles.field, styles.divider]}>
          <Text style={styles.label}>Amount ({amount?.currency ?? HOME_CURRENCY})</Text>
          <TextInput
            ref={amountInput}
            style={styles.input}
            value={amountText}
            onChangeText={setAmountText}
            placeholder="0.00"
            placeholderTextColor={colors.secondaryLabel}
            keyboardType="numbers-and-punctuation"
            returnKeyType="done"
          />
        </View>
        <View style={[styles.field, styles.divider]}>
          <Text style={styles.label}>When</Text>
          <Host style={styles.datePicker} alignment="trailing">
            <DatePicker
              selection={occurredAt}
              displayedComponents={['date', 'hourAndMinute']}
              range={{ end: new Date() }}
              onDateChange={setOccurredAt}
            />
          </Host>
        </View>
      </View>
      <Text style={styles.footnote}>For another currency, type it before the amount, like “USD 20”.</Text>
      <Text style={styles.sectionTitle}>Category</Text>
      <View style={styles.categoryGroup}>
        <CategoryGrid selected={category} onPick={setCategory} />
      </View>
      {isPasteButtonAvailable && (
        <View style={styles.pasteRow}>
          <Text style={styles.pasteHint}>A bank SMS didn’t log? Copy it from Messages and paste it here.</Text>
          <ClipboardPasteButton
            style={styles.pasteButton}
            acceptedContentTypes={['plain-text']}
            displayMode="iconAndLabel"
            onPress={logPastedBankSms}
          />
        </View>
      )}
    </ScrollView>
  );
}

function showPastedSmsOutcome(outcome: PastedSmsOutcome) {
  if (outcome === 'logged') return router.back();
  if (outcome === 'already-logged') return Alert.alert('Already logged', 'Spentry already has this SMS.');
  Alert.alert('Not a purchase SMS', 'Paste the full text of a BML or MIB card purchase SMS.');
}

const styles = StyleSheet.create({
  sheet: { paddingHorizontal: 20, paddingTop: 18, paddingBottom: 24 },
  topBar: { flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center', minHeight: 32 },
  title: { fontSize: 17, fontWeight: '600', color: colors.label },
  group: { marginTop: 16, borderRadius: 12, backgroundColor: colors.groupedFill, paddingLeft: 14 },
  field: { flexDirection: 'row', alignItems: 'center', gap: 12, minHeight: 46, paddingRight: 14 },
  divider: { borderTopWidth: StyleSheet.hairlineWidth, borderTopColor: colors.separator },
  label: { fontSize: 16, color: colors.secondaryLabel },
  input: { flex: 1, fontSize: 16, color: colors.label, textAlign: 'right', paddingVertical: 12 },
  datePicker: { flex: 1, height: 46 },
  categoryGroup: { marginTop: 8, padding: 6, borderRadius: 12, backgroundColor: colors.groupedFill },
  sectionTitle: { fontSize: 13, fontWeight: '600', color: colors.secondaryLabel, marginTop: 20, marginLeft: 4 },
  pasteRow: { flexDirection: 'row', alignItems: 'center', gap: 12, marginTop: 20, marginHorizontal: 4 },
  pasteHint: { flex: 1, fontSize: 13, lineHeight: 18, color: colors.secondaryLabel },
  pasteButton: { width: 100, height: 36 },
  footnote: { fontSize: 13, lineHeight: 18, color: colors.secondaryLabel, marginTop: 8, marginHorizontal: 4 },
});
