import { DatePicker, Host } from '@expo/ui/swift-ui';
import { router } from 'expo-router';
import { useSQLiteContext } from 'expo-sqlite';
import { useState } from 'react';
import { Alert, StyleSheet, Text, TextInput, View } from 'react-native';

import { CategoryGrid } from '@/components/category-grid';
import { GlassButton } from '@/components/glass-button';
import { colors } from '@/constants/colors';
import { addCashTransaction } from '@/db/sms-store';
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
      </View>
      <Text style={styles.footnote}>For another currency, type it before the amount, like “USD 20”.</Text>
      <Text style={styles.sectionTitle}>Category</Text>
      <View style={styles.categoryGroup}>
        <CategoryGrid selected={category} onPick={setCategory} />
      </View>
    </View>
  );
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
  footnote: { fontSize: 13, lineHeight: 18, color: colors.secondaryLabel, marginTop: 8, marginHorizontal: 4 },
});
