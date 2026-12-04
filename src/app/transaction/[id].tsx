import { router, useLocalSearchParams } from 'expo-router';
import { useSQLiteContext } from 'expo-sqlite';
import { SymbolView } from 'expo-symbols';
import { useCallback, useState } from 'react';
import { Alert, Pressable, StyleSheet, Text, TextInput, View } from 'react-native';

import { CategoryIcon } from '@/components/category-icon';
import { GlassButton } from '@/components/glass-button';
import { LoanReturns, LoanSwitchRow } from '@/components/loan-section';
import { SwitchRow } from '@/components/native-switch';
import { colors } from '@/constants/colors';
import type { Database } from '@/db/database';
import {
  deleteTransaction,
  editTransaction,
  getTransactionDetail,
  setSelfTransfer,
  type TransactionDetail,
} from '@/db/sms-store';
import { useDatabaseQuery } from '@/db/use-database-query';
import { describeError } from '@/describe-error';
import { fullDateTime } from '@/transactions/calendar';
import { categoryById } from '@/transactions/categories';
import { formatAmount, HOME_CURRENCY } from '@/transactions/money';
import { parseAmount } from '@/transactions/transfer-reply';

export default function TransactionDetailScreen() {
  const { id } = useLocalSearchParams<'/transaction/[id]'>();
  const loadDetail = useCallback((db: Database) => getTransactionDetail(db, Number(id)), [id]);
  const detail = useDatabaseQuery(loadDetail);

  if (detail.status === 'loading') return null;
  if (detail.status === 'error') {
    return <Text style={[styles.message, styles.destructive]}>Couldn&apos;t load this: {detail.message}</Text>;
  }
  if (!detail.data) return <Text style={styles.message}>This was deleted.</Text>;
  return <Detail transaction={detail.data} />;
}

function Detail({ transaction }: { transaction: TransactionDetail }) {
  const [isEditing, setIsEditing] = useState(false);

  return isEditing ? (
    <EditForm transaction={transaction} onDone={() => setIsEditing(false)} />
  ) : (
    <Summary transaction={transaction} onEdit={() => setIsEditing(true)} />
  );
}

function Summary({ transaction, onEdit }: { transaction: TransactionDetail; onEdit: () => void }) {
  const db = useSQLiteContext();
  const { merchant, currency, amountMinor } = transaction;
  const noun = transaction.kind === 'transfer' ? 'transfer' : 'purchase';
  const category = categoryById(transaction.category);

  const chooseCategory = () =>
    router.push({ pathname: '/choose-category', params: { transactionId: transaction.id } });

  const confirmDelete = () => {
    const hasSms = transaction.smsBody !== null;
    const hasReturns = Boolean(transaction.loan?.returnedMinor);
    const alsoDeleted =
      hasSms && hasReturns ? 'Its SMS and returns are' : hasSms ? 'Its SMS is' : hasReturns ? 'Its returns are' : null;
    const consequence = `${alsoDeleted ? `${alsoDeleted} deleted too. ` : ''}This can’t be undone.`;
    Alert.alert(`Delete this ${noun}?`, consequence, [
      { text: 'Cancel', style: 'cancel' },
      {
        text: 'Delete',
        style: 'destructive',
        onPress: () =>
          deleteTransaction(db, transaction.id)
            .then(() => router.back())
            .catch((error: unknown) => Alert.alert(`Couldn’t delete the ${noun}`, describeError(error))),
      },
    ]);
  };

  return (
    <View style={styles.sheet}>
      <View style={styles.topBar}>
        <View />
        <GlassButton label="Edit" onPress={onEdit} />
      </View>

      <View style={styles.hero}>
        <CategoryIcon category={transaction.category} size={56} />
        <Text style={styles.merchant} selectable>
          {merchant}
        </Text>
        <Text style={styles.amount}>
          <Text style={styles.currency}>{currency} </Text>
          {formatAmount(amountMinor)}
        </Text>
        <Text style={styles.when}>{fullDateTime(transaction.occurredAt)}</Text>
      </View>

      <View style={styles.group}>
        {summaryFields(transaction).map(([label, value], index) => (
          <View key={label} style={[styles.field, index > 0 && styles.divider]}>
            <Text style={styles.fieldLabel}>{label}</Text>
            <Text style={styles.fieldValue} selectable>
              {value}
            </Text>
          </View>
        ))}
        <Pressable
          onPress={chooseCategory}
          accessibilityRole="button"
          accessibilityLabel={`Category, ${category.label}`}
          style={[styles.field, styles.divider]}>
          <Text style={styles.fieldLabel}>Category</Text>
          <Text style={[styles.fieldValue, styles.link]}>{category.label}</Text>
          <SymbolView name="chevron.right" size={12} weight="semibold" tintColor="gray" />
        </Pressable>
        {transaction.kind === 'transfer' && <SelfTransferSwitchRow transaction={transaction} />}
        {!transaction.isSelfTransfer && <LoanSwitchRow transaction={transaction} />}
      </View>
      <Footnote transaction={transaction} />
      <LoanReturns transaction={transaction} />

      {transaction.slipText !== null && <OriginalText title="Transfer slip" text={transaction.slipText} />}
      {transaction.smsBody !== null && <OriginalText title="Original SMS" text={transaction.smsBody} />}

      <View style={styles.deleteButton}>
        <GlassButton
          label={`Delete ${noun === 'transfer' ? 'Transfer' : 'Purchase'}`}
          onPress={confirmDelete}
          role="destructive"
          fullWidth
        />
      </View>
    </View>
  );
}

function SelfTransferSwitchRow({ transaction }: { transaction: TransactionDetail }) {
  const db = useSQLiteContext();
  const fail = (error: unknown) => Alert.alert('Couldn’t change it', describeError(error));
  const toggle = (on: boolean) => {
    if (!on || !transaction.loan?.returnedMinor) return setSelfTransfer(db, transaction.id, on).catch(fail);
    Alert.alert('Make it a self transfer?', 'It stops being a loan, and its returns are deleted.', [
      { text: 'Cancel', style: 'cancel' },
      { text: 'Delete Returns', style: 'destructive', onPress: () => setSelfTransfer(db, transaction.id, true).catch(fail) },
    ]);
  };
  return <SwitchRow label="Self transfer" value={transaction.isSelfTransfer} onValueChange={toggle} />;
}

function Footnote({ transaction }: { transaction: TransactionDetail }) {
  const notes: string[] = [];
  if (transaction.kind === 'transfer' && transaction.slipText === null) {
    notes.push(
      transaction.bank === 'BML'
        ? 'BML doesn’t text transfer amounts, so the name and amount are yours.'
        : `${transaction.bank}’s SMS doesn’t say who you paid. Paste the transfer slip, or edit to add the name.`,
    );
  }
  if (transaction.currency !== HOME_CURRENCY) {
    notes.push(`Charged in ${transaction.currency}. Not converted to ${HOME_CURRENCY}.`);
  }
  return notes.length > 0 ? <Text style={styles.footnote}>{notes.join(' ')}</Text> : null;
}

function OriginalText({ title, text }: { title: string; text: string }) {
  const [isOpen, setIsOpen] = useState(false);

  return (
    <View style={[styles.group, styles.smsGroup]}>
      <Pressable
        onPress={() => setIsOpen(!isOpen)}
        accessibilityRole="button"
        accessibilityLabel={title}
        accessibilityState={{ expanded: isOpen }}
        style={styles.disclosure}>
        <Text style={styles.disclosureLabel}>{title}</Text>
        <SymbolView name={isOpen ? 'chevron.up' : 'chevron.down'} size={13} weight="semibold" tintColor="gray" />
      </Pressable>
      {isOpen && (
        <Text style={[styles.sms, styles.divider]} selectable>
          {text}
        </Text>
      )}
    </View>
  );
}

function EditForm({ transaction, onDone }: { transaction: TransactionDetail; onDone: () => void }) {
  const db = useSQLiteContext();
  const [merchant, setMerchant] = useState(transaction.merchant);
  const [amountText, setAmountText] = useState(formatAmount(transaction.amountMinor));
  const amount = parseAmount(amountText, transaction.currency);
  const canSave = merchant.trim() !== '' && amount !== null;

  const save = () => {
    if (!amount) return;
    editTransaction(db, transaction.id, { merchant: merchant.trim(), ...amount })
      .then(onDone)
      .catch((error: unknown) => Alert.alert('Couldn’t save your changes', describeError(error)));
  };

  return (
    <View style={styles.sheet}>
      <View style={styles.topBar}>
        <GlassButton label="Cancel" onPress={onDone} />
        <Text style={styles.topBarTitle}>Edit</Text>
        <GlassButton label="Save" onPress={save} isDisabled={!canSave} prominent />
      </View>

      <View style={[styles.group, styles.editGroup]}>
        <View style={styles.field}>
          <Text style={styles.fieldLabel}>{transaction.kind === 'card' ? 'Merchant' : 'Paid to'}</Text>
          <TextInput
            style={styles.input}
            value={merchant}
            onChangeText={setMerchant}
            autoFocus
            autoCapitalize="words"
            returnKeyType="done"
            clearButtonMode="while-editing"
          />
        </View>
        <View style={[styles.field, styles.divider]}>
          <Text style={styles.fieldLabel}>Amount ({amount?.currency ?? transaction.currency})</Text>
          <TextInput
            style={styles.input}
            value={amountText}
            onChangeText={setAmountText}
            keyboardType="numbers-and-punctuation"
            returnKeyType="done"
            onSubmitEditing={canSave ? save : undefined}
          />
        </View>
      </View>
      <Text style={styles.footnote}>
        {transaction.kind === 'card'
          ? `A new name applies to every purchase the bank calls “${transaction.merchantInSms}”, including future ones. `
          : ''}
        To change the currency, type it before the amount, like “USD 20”.
      </Text>
    </View>
  );
}

function summaryFields(transaction: TransactionDetail): [label: string, value: string][] {
  if (transaction.kind === 'cash') return [['Paid with', 'Cash']];
  if (transaction.kind === 'transfer') return [['From', `${transaction.bank} account`]];
  const card = transaction.cardLast4 ? `${transaction.bank} ••${transaction.cardLast4}` : `${transaction.bank} card`;
  const fields: [label: string, value: string][] = [['Card', card]];
  if (transaction.merchantCountry) fields.push(['Country', transaction.merchantCountry]);
  return fields;
}

const styles = StyleSheet.create({
  sheet: { paddingHorizontal: 20, paddingTop: 18, paddingBottom: 12 },
  message: { padding: 32, textAlign: 'center', fontSize: 15, color: colors.secondaryLabel },
  topBar: { flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center', minHeight: 32 },
  topBarTitle: { fontSize: 17, fontWeight: '600', color: colors.label },
  textButtonBold: { fontWeight: '600' },
  textButtonDisabled: { opacity: 0.35 },
  hero: { alignItems: 'center', gap: 4, paddingTop: 2, paddingBottom: 22 },
  merchant: { fontSize: 20, fontWeight: '600', color: colors.label, marginTop: 8, textAlign: 'center' },
  amount: { fontSize: 34, fontWeight: '600', letterSpacing: -0.6, fontVariant: ['tabular-nums'], color: colors.label },
  currency: { fontSize: 18, fontWeight: '500', letterSpacing: 0, color: colors.secondaryLabel },
  when: { fontSize: 15, color: colors.secondaryLabel },
  group: { borderRadius: 12, backgroundColor: colors.groupedFill, paddingLeft: 14 },
  editGroup: { marginTop: 16 },
  smsGroup: { marginTop: 16 },
  field: { flexDirection: 'row', alignItems: 'center', gap: 12, minHeight: 46, paddingRight: 14 },
  divider: { borderTopWidth: StyleSheet.hairlineWidth, borderTopColor: colors.separator },
  fieldLabel: { fontSize: 16, color: colors.secondaryLabel },
  link: { color: colors.tint },
  fieldValue: { flex: 1, fontSize: 16, color: colors.label, fontVariant: ['tabular-nums'], textAlign: 'right' },
  input: { flex: 1, fontSize: 16, color: colors.label, textAlign: 'right', paddingVertical: 12 },
  footnote: { fontSize: 13, lineHeight: 18, color: colors.secondaryLabel, marginTop: 8, marginHorizontal: 4 },
  disclosure: { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', minHeight: 46, paddingRight: 14 },
  disclosureLabel: { fontSize: 16, color: colors.label },
  sms: { fontFamily: 'Menlo', fontSize: 12.5, lineHeight: 18, color: colors.label, paddingVertical: 12, paddingRight: 14 },
  deleteButton: { marginTop: 20 },
  destructive: { color: colors.destructive },
});
