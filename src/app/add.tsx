import { Button, DatePicker, HStack, Host, Image, Menu, Text as SwiftText } from '@expo/ui/swift-ui';
import { buttonStyle, controlSize } from '@expo/ui/swift-ui/modifiers';
import { ClipboardPasteButton, isPasteButtonAvailable, type PasteEventPayload } from 'expo-clipboard';
import { router } from 'expo-router';
import { useSQLiteContext } from 'expo-sqlite';
import { useCallback, useState } from 'react';
import {
  Alert,
  InputAccessoryView,
  Keyboard,
  Pressable,
  StyleSheet,
  Text,
  TextInput,
  useColorScheme,
  View,
} from 'react-native';

import { CategoryGrid } from '@/components/category-grid';
import { GlassButton } from '@/components/glass-button';
import { colors } from '@/constants/colors';
import type { Database } from '@/db/database';
import {
  addCashTransaction,
  lastCashCategoryFor,
  listUsedCurrencies,
  logPastedSms,
  type PastedSmsOutcome,
} from '@/db/sms-store';
import { useDatabaseQuery } from '@/db/use-database-query';
import { describeError } from '@/describe-error';
import { guessCategory, type CategoryId } from '@/transactions/categories';
import { HOME_CURRENCY } from '@/transactions/money';
import { parseAmount } from '@/transactions/transfer-reply';

const KEYBOARD_BAR_ID = 'add-cash-keyboard-bar';
const ALWAYS_OFFERED_CURRENCIES = [HOME_CURRENCY, 'USD'];
// UIPasteControl takes plain color strings, not iOS dynamic colors; these match tertiarySystemFill on the sheet.
const PASTE_BUTTON_COLORS = {
  light: { background: '#E3E3E8', foreground: '#000000' },
  dark: { background: '#3A3A3C', foreground: '#FFFFFF' },
};

export default function AddCashScreen() {
  const db = useSQLiteContext();
  const [amountText, setAmountText] = useState('');
  const [currency, setCurrency] = useState(HOME_CURRENCY);
  const [merchant, setMerchant] = useState('');
  const [occurredAt, setOccurredAt] = useState(() => new Date());
  const [pickedCategory, setPickedCategory] = useState<CategoryId | null>(null);
  const [isMerchantFocused, setIsMerchantFocused] = useState(false);
  const pastCategory = useLastCashCategory(merchant);
  const category = pickedCategory ?? pastCategory ?? guessCategory(merchant);
  const pasteColors = PASTE_BUTTON_COLORS[useColorScheme() === 'light' ? 'light' : 'dark'];
  const amount = parseAmount(amountText, currency);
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
    <Pressable style={styles.sheet} onPress={Keyboard.dismiss} accessible={false}>
      <View style={styles.topBar}>
        <GlassButton label="Cancel" onPress={() => router.back()} />
        <Text style={styles.title}>Cash spending</Text>
        <GlassButton label="Add" onPress={save} isDisabled={!canSave} prominent />
      </View>

      <View style={styles.entry}>
        <View style={styles.hero}>
          <CurrencyMenu currency={currency} onChange={setCurrency} />
          <TextInput
            style={styles.amount}
            value={amountText}
            onChangeText={setAmountText}
            placeholder="0.00"
            placeholderTextColor={colors.secondaryLabel}
            keyboardType="decimal-pad"
            autoFocus
            inputAccessoryViewID={KEYBOARD_BAR_ID}
            accessibilityLabel={`Amount in ${currency}`}
          />
          <TextInput
            style={[styles.merchant, isMerchantFocused && styles.focused]}
            value={merchant}
            onChangeText={setMerchant}
            placeholder="Paid to…"
            placeholderTextColor={colors.secondaryLabel}
            autoCapitalize="words"
            returnKeyType="done"
            inputAccessoryViewID={KEYBOARD_BAR_ID}
            onFocus={() => setIsMerchantFocused(true)}
            onBlur={() => setIsMerchantFocused(false)}
            accessibilityLabel="Paid to"
          />
        </View>

        <View style={styles.chips}>
          <Host matchContents>
            <DatePicker
              selection={occurredAt}
              displayedComponents={['date', 'hourAndMinute']}
              range={{ end: new Date() }}
              onDateChange={setOccurredAt}
            />
          </Host>
          {isPasteButtonAvailable && (
            <ClipboardPasteButton
              style={styles.pasteButton}
              acceptedContentTypes={['plain-text']}
              displayMode="iconAndLabel"
              cornerStyle="capsule"
              backgroundColor={pasteColors.background}
              foregroundColor={pasteColors.foreground}
              onPress={logPastedBankSms}
            />
          )}
        </View>
      </View>

      <View style={styles.categoryTray}>
        <Text style={styles.trayTitle}>Category</Text>
        <CategoryGrid
          selected={category === 'other' && !pickedCategory ? null : category}
          onPick={setPickedCategory}
          compact
        />
      </View>

      <InputAccessoryView nativeID={KEYBOARD_BAR_ID}>
        <View style={styles.keyboardBar}>
          <GlassButton label="Done" onPress={Keyboard.dismiss} />
        </View>
      </InputAccessoryView>
    </Pressable>
  );
}

function useLastCashCategory(merchant: string): CategoryId | null {
  const name = merchant.trim();
  const loadLastCategory = useCallback(
    (db: Database) => (name ? lastCashCategoryFor(db, name) : Promise.resolve(null)),
    [name],
  );
  const lastCategory = useDatabaseQuery(loadLastCategory);
  return lastCategory.status === 'ready' ? lastCategory.data : null;
}

function CurrencyMenu({ currency, onChange }: { currency: string; onChange: (currency: string) => void }) {
  const used = useDatabaseQuery(loadUsedCurrencies);
  const offered = [...new Set([...ALWAYS_OFFERED_CURRENCIES, ...(used.status === 'ready' ? used.data : [])])];

  return (
    <Host matchContents>
      <Menu
        label={
          <HStack spacing={4}>
            <SwiftText>{currency}</SwiftText>
            <Image systemName="chevron.down" size={11} />
          </HStack>
        }
        modifiers={[buttonStyle('glass'), controlSize('small')]}>
        {offered.map((option) => (
          <Button
            key={option}
            label={option}
            systemImage={option === currency ? 'checkmark' : undefined}
            onPress={() => onChange(option)}
          />
        ))}
      </Menu>
    </Host>
  );
}

function loadUsedCurrencies(db: Database) {
  return listUsedCurrencies(db);
}

function showPastedSmsOutcome(outcome: PastedSmsOutcome) {
  if (outcome === 'logged') return router.back();
  if (outcome === 'already-logged') return Alert.alert('Already logged', 'Spentry already has this SMS.');
  Alert.alert('Not a purchase SMS', 'Paste the full text of a BML or MIB card purchase SMS.');
}

const styles = StyleSheet.create({
  sheet: { flex: 1, paddingHorizontal: 20, paddingTop: 18 },
  topBar: { flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center', minHeight: 32 },
  title: { fontSize: 17, fontWeight: '600', color: colors.label },
  entry: { flex: 1, justifyContent: 'center', paddingBottom: 12 },
  hero: { alignItems: 'center', gap: 6 },
  amount: {
    alignSelf: 'stretch',
    textAlign: 'center',
    fontSize: 64,
    fontWeight: '600',
    fontVariant: ['tabular-nums'],
    letterSpacing: -1,
    color: colors.label,
    paddingVertical: 4,
  },
  merchant: {
    width: '80%',
    marginTop: 10,
    paddingVertical: 12,
    paddingHorizontal: 14,
    borderRadius: 12,
    borderCurve: 'continuous',
    borderWidth: 1.5,
    borderColor: 'transparent',
    backgroundColor: colors.groupedFill,
    fontSize: 17,
    textAlign: 'center',
    color: colors.label,
  },
  focused: { borderColor: colors.accent },
  chips: { flexDirection: 'row', flexWrap: 'wrap', justifyContent: 'center', alignItems: 'center', gap: 8, marginTop: 24 },
  pasteButton: { width: 100, height: 34 },
  categoryTray: {
    marginHorizontal: -8,
    paddingTop: 12,
    paddingBottom: 34,
    borderTopWidth: StyleSheet.hairlineWidth,
    borderTopColor: colors.separator,
  },
  trayTitle: { fontSize: 13, fontWeight: '600', color: colors.secondaryLabel, marginLeft: 12, marginBottom: 6 },
  keyboardBar: {
    flexDirection: 'row',
    justifyContent: 'flex-end',
    alignItems: 'center',
    paddingHorizontal: 12,
    paddingVertical: 8,
  },
});
