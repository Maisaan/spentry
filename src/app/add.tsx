import { DatePicker, Host } from '@expo/ui/swift-ui';
import { router } from 'expo-router';
import { useSQLiteContext } from 'expo-sqlite';
import { SymbolView } from 'expo-symbols';
import { useState } from 'react';
import { Alert, Pressable, StyleSheet, Text, TextInput, View } from 'react-native';

import { CategoryIcon } from '@/components/category-icon';
import { pickCategory } from '@/components/pick-category';
import { colors } from '@/constants/colors';
import { addCashTransaction } from '@/db/sms-store';
import { describeError } from '@/describe-error';
import { categoryById, type CategoryId } from '@/transactions/categories';
import { HOME_CURRENCY } from '@/transactions/money';
import { parseAmount } from '@/transactions/transfer-reply';

export default function AddCashScreen() {
  const db = useSQLiteContext();
  const [merchant, setMerchant] = useState('');
  const [amountText, setAmountText] = useState('');
  const [occurredAt, setOccurredAt] = useState(() => new Date());
  const [category, setCategory] = useState<CategoryId>('other');
  const amount = parseAmount(amountText);
  const canSave = merchant.trim() !== '' && amount !== null;

  const save = () => {
    if (!amount) return;
    addCashTransaction(db, { merchant: merchant.trim(), ...amount, occurredAt, category })
      .then(() => router.back())
      .catch((error: unknown) => Alert.alert('Couldn’t add it', describeError(error)));
  };

  return (
    <View style={styles.sheet}>
      <View style={styles.topBar}>
        <TextButton label="Cancel" onPress={() => router.back()} />
        <Text style={styles.title}>Cash spending</Text>
        <TextButton label="Add" onPress={save} disabled={!canSave} bold />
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
          />
        </View>
        <View style={[styles.field, styles.divider]}>
          <Text style={styles.label}>Amount ({amount?.currency ?? HOME_CURRENCY})</Text>
          <TextInput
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
          <Host style={styles.datePicker}>
            <DatePicker
              selection={occurredAt}
              displayedComponents={['date', 'hourAndMinute']}
              range={{ end: new Date() }}
              onDateChange={setOccurredAt}
            />
          </Host>
        </View>
        <Pressable
          onPress={() => pickCategory('Category', setCategory)}
          accessibilityRole="button"
          accessibilityLabel={`Category, ${categoryById(category).label}`}
          style={[styles.field, styles.divider]}>
          <Text style={styles.label}>Category</Text>
          <View style={styles.categoryValue}>
            <CategoryIcon category={category} size={24} />
            <Text style={styles.categoryLabel}>{categoryById(category).label}</Text>
            <SymbolView name="chevron.up.chevron.down" size={12} weight="semibold" tintColor="gray" />
          </View>
        </Pressable>
      </View>
      <Text style={styles.footnote}>For another currency, type it before the amount, like “USD 20”.</Text>
    </View>
  );
}

function TextButton({
  label,
  onPress,
  disabled = false,
  bold = false,
}: {
  label: string;
  onPress: () => void;
  disabled?: boolean;
  bold?: boolean;
}) {
  return (
    <Pressable onPress={onPress} disabled={disabled} accessibilityRole="button" hitSlop={10}>
      <Text style={[styles.textButton, bold && styles.bold, disabled && styles.disabled]}>{label}</Text>
    </Pressable>
  );
}

const styles = StyleSheet.create({
  sheet: { paddingHorizontal: 20, paddingTop: 18, paddingBottom: 24 },
  topBar: { flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center', minHeight: 32 },
  title: { fontSize: 17, fontWeight: '600', color: colors.label },
  textButton: { fontSize: 17, color: colors.tint },
  bold: { fontWeight: '600' },
  disabled: { opacity: 0.35 },
  group: { marginTop: 16, borderRadius: 12, backgroundColor: colors.groupedFill, paddingLeft: 14 },
  field: { flexDirection: 'row', alignItems: 'center', gap: 12, minHeight: 46, paddingRight: 14 },
  divider: { borderTopWidth: StyleSheet.hairlineWidth, borderTopColor: colors.separator },
  label: { fontSize: 16, color: colors.secondaryLabel },
  input: { flex: 1, fontSize: 16, color: colors.label, textAlign: 'right', paddingVertical: 12 },
  datePicker: { flex: 1, height: 46 },
  categoryValue: { flex: 1, flexDirection: 'row', alignItems: 'center', justifyContent: 'flex-end', gap: 8 },
  categoryLabel: { fontSize: 16, color: colors.tint },
  footnote: { fontSize: 13, lineHeight: 18, color: colors.secondaryLabel, marginTop: 8, marginHorizontal: 4 },
});
