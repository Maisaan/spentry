import { Button, DatePicker, HStack, Host, Image, Label, Menu, Text as SwiftText } from '@expo/ui/swift-ui';
import { buttonStyle, controlSize } from '@expo/ui/swift-ui/modifiers';
import { router, useLocalSearchParams } from 'expo-router';
import { useSQLiteContext } from 'expo-sqlite';
import { useCallback, useState, useTransition } from 'react';
import { Alert, InputAccessoryView, Keyboard, Pressable, StyleSheet, Text, TextInput, View } from 'react-native';

import { CategoryGrid } from '@/components/category-grid';
import { GlassButton } from '@/components/glass-button';
import { iconsaxAssetName } from '@/components/iconsax-symbol';
import { NativeSwitch } from '@/components/native-switch';
import { colors } from '@/constants/colors';
import type { Database } from '@/db/database';
import { addCashTransaction, lastCashCategoryFor, listUsedCurrencies, logSlipTransfer } from '@/db/sms-store';
import { useDatabaseQuery } from '@/db/use-database-query';
import { describeError } from '@/describe-error';
import { decodeSlipParam } from '@/slips/slip-param';
import { guessCategory, type CategoryId } from '@/transactions/categories';
import { HOME_CURRENCY } from '@/transactions/money';
import { parseAmount } from '@/transactions/transfer-reply';

const KEYBOARD_BAR_ID = 'add-cash-keyboard-bar';
const ALWAYS_OFFERED_CURRENCIES = [HOME_CURRENCY, 'USD'];

/** Adds cash spending, or a transfer read from a pasted slip once you've checked it. */
export default function AddScreen() {
  const db = useSQLiteContext();
  const slip = decodeSlipParam(useLocalSearchParams().slip);
  const [amountText, setAmountText] = useState(slip ? (slip.amountMinor / 100).toFixed(2) : '');
  const [currency, setCurrency] = useState(slip?.currency ?? HOME_CURRENCY);
  const [merchant, setMerchant] = useState(slip?.recipient ?? '');
  const [occurredAt, setOccurredAt] = useState(() => (slip ? new Date(slip.occurredAt) : new Date()));
  const [pickedCategory, setPickedCategory] = useState<CategoryId | null>(null);
  const [isSelfTransfer, setIsSelfTransfer] = useState(slip?.isSelfTransfer ?? false);
  const [isMerchantFocused, setIsMerchantFocused] = useState(false);
  const pastCategory = useLastCashCategory(slip ? '' : merchant);
  const category = pickedCategory ?? (slip ? 'transfers' : (pastCategory ?? guessCategory(merchant)));
  const amount = parseAmount(amountText, currency);
  const [isSaving, startSaving] = useTransition();
  const canSave = merchant.trim() !== '' && amount !== null && !isSaving;

  const save = () => {
    if (!amount || isSaving) return;
    const entry = { merchant: merchant.trim(), ...amount, occurredAt, category };
    startSaving(async () => {
      try {
        await (slip
          ? logSlipTransfer(db, {
              ...entry,
              category: pickedCategory,
              bank: slip.bank,
              slipText: slip.text,
              isSelfTransfer,
              slip,
            })
          : addCashTransaction(db, entry));
        router.back();
      } catch (error) {
        Alert.alert('Couldn’t add it', describeError(error));
      }
    });
  };

  return (
    <Pressable style={styles.sheet} onPress={Keyboard.dismiss} accessible={false}>
      <View style={styles.topBar}>
        <GlassButton label="Cancel" onPress={() => router.back()} />
        <Text style={styles.title}>{slip ? `${slip.bank} transfer` : 'Cash spending'}</Text>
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
            autoFocus={!slip}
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
        </View>
        {slip && (
          <View style={styles.selfTransfer}>
            <Text style={styles.selfTransferLabel}>Self transfer</Text>
            <NativeSwitch label="Self transfer" value={isSelfTransfer} onValueChange={setIsSelfTransfer} />
          </View>
        )}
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
    async (db: Database) => ({ name, category: name ? await lastCashCategoryFor(db, name) : null }),
    [name],
  );
  const lastCategory = useDatabaseQuery(loadLastCategory);
  return lastCategory.status === 'ready' && lastCategory.data.name === name ? lastCategory.data.category : null;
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
            <Image assetName={iconsaxAssetName('arrow-down')} size={11} />
          </HStack>
        }
        modifiers={[buttonStyle('glass'), controlSize('small')]}>
        {offered.map((option) => (
          <Button key={option} onPress={() => onChange(option)}>
            {option === currency ? (
              <Label title={option} icon={<Image assetName={iconsaxAssetName('check')} />} />
            ) : (
              <SwiftText>{option}</SwiftText>
            )}
          </Button>
        ))}
      </Menu>
    </Host>
  );
}

function loadUsedCurrencies(db: Database) {
  return listUsedCurrencies(db);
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
  selfTransfer: { flexDirection: 'row', justifyContent: 'center', alignItems: 'center', gap: 10, marginTop: 16 },
  selfTransferLabel: { fontSize: 15, color: colors.secondaryLabel },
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
