import * as Clipboard from 'expo-clipboard';
import { useSQLiteContext } from 'expo-sqlite';
import { Alert, FlatList, Pressable, StyleSheet, Text, View } from 'react-native';

import { colors } from '@/constants/colors';
import { deleteUnrecognizedSms, listUnrecognizedSms, type UnrecognizedSms } from '@/db/sms-store';
import { useDatabaseQuery } from '@/db/use-database-query';
import { describeError } from '@/describe-error';

const receivedFormat = new Intl.DateTimeFormat('en-GB', { dateStyle: 'medium', timeStyle: 'short' });

export default function ReviewScreen() {
  const db = useSQLiteContext();
  const messages = useDatabaseQuery(listUnrecognizedSms);

  const dismiss = (sms: UnrecognizedSms) =>
    deleteUnrecognizedSms(db, sms.id).catch((error: unknown) =>
      Alert.alert('Couldn’t dismiss the SMS', describeError(error)),
    );

  // Bank SMS can carry one-time codes; this keeps them out of Android's clipboard previews.
  const copy = (sms: UnrecognizedSms) => Clipboard.setStringAsync(sms.body, { android: { isSensitive: true } });

  if (messages.status === 'loading') return null;

  return (
    <FlatList
      data={messages.status === 'ready' ? messages.data : []}
      keyExtractor={(sms) => String(sms.id)}
      contentInsetAdjustmentBehavior="automatic"
      contentContainerStyle={styles.content}
      ListHeaderComponent={
        messages.status === 'error' ? (
          <Text style={[styles.intro, styles.error]}>Couldn&apos;t load messages: {messages.message}</Text>
        ) : (
          <Text style={styles.intro}>
            These messages didn&apos;t match a BML or MIB purchase, so they weren&apos;t added.
          </Text>
        )
      }
      ListEmptyComponent={
        messages.status === 'ready' ? <Text style={styles.empty}>Nothing to review.</Text> : undefined
      }
      ListFooterComponent={
        messages.status === 'ready' && messages.data.length > 0 ? (
          <Text style={styles.hint}>If a real purchase shows up here, the bank changed its SMS format.</Text>
        ) : undefined
      }
      renderItem={({ item }) => (
        <View style={styles.card}>
          <Text style={styles.meta}>{receivedFormat.format(new Date(item.receivedAt))}</Text>
          <Text style={styles.body} selectable>
            {item.body}
          </Text>
          <View style={styles.actions}>
            <Pressable onPress={() => copy(item)} accessibilityRole="button" style={styles.action}>
              <Text style={styles.actionLabel}>Copy</Text>
            </Pressable>
            <Pressable
              onPress={() => dismiss(item)}
              accessibilityRole="button"
              style={[styles.action, styles.primaryAction]}>
              <Text style={[styles.actionLabel, styles.primaryActionLabel]}>Dismiss</Text>
            </Pressable>
          </View>
        </View>
      )}
    />
  );
}

const styles = StyleSheet.create({
  content: { paddingHorizontal: 20, paddingBottom: 32, gap: 12 },
  intro: { fontSize: 15, lineHeight: 21, color: colors.secondaryLabel, paddingTop: 4, paddingBottom: 4 },
  error: { color: colors.destructive },
  empty: { padding: 32, textAlign: 'center', fontSize: 15, color: colors.secondaryLabel },
  hint: { fontSize: 13, lineHeight: 18, color: colors.secondaryLabel, textAlign: 'center', paddingTop: 8 },
  card: { borderRadius: 14, padding: 14, gap: 8, backgroundColor: colors.groupedFill },
  meta: { fontSize: 13, color: colors.secondaryLabel },
  body: { fontSize: 16, lineHeight: 22, color: colors.label },
  actions: { flexDirection: 'row', gap: 8, marginTop: 6 },
  action: { flex: 1, alignItems: 'center', paddingVertical: 10, borderRadius: 10, backgroundColor: colors.background },
  primaryAction: { backgroundColor: colors.accent },
  actionLabel: { fontSize: 15, fontWeight: '600', color: colors.label },
  primaryActionLabel: { color: 'white' },
});
