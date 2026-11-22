import { useSQLiteContext } from 'expo-sqlite';
import { Alert, FlatList, Pressable, StyleSheet, Text, View } from 'react-native';

import { colors } from '@/constants/colors';
import { deleteUnrecognizedSms, listUnrecognizedSms, type UnrecognizedSms } from '@/db/sms-store';
import { useDatabaseQuery } from '@/db/use-database-query';
import { describeError } from '@/describe-error';

export default function UnrecognizedSmsScreen() {
  const db = useSQLiteContext();
  const messages = useDatabaseQuery(listUnrecognizedSms);

  const confirmDelete = (sms: UnrecognizedSms) => {
    Alert.alert('Delete this SMS?', 'Spentry will forget it. This can’t be undone.', [
      { text: 'Cancel', style: 'cancel' },
      {
        text: 'Delete',
        style: 'destructive',
        onPress: () =>
          deleteUnrecognizedSms(db, sms.id).catch((error: unknown) =>
            Alert.alert('Couldn’t delete the SMS', describeError(error)),
          ),
      },
    ]);
  };

  if (messages.status === 'loading') return null;

  if (messages.status === 'error') {
    return <Text style={[styles.empty, styles.error]}>Couldn&apos;t load messages: {messages.message}</Text>;
  }

  return (
    <FlatList
      data={messages.data}
      keyExtractor={(sms) => String(sms.id)}
      contentInsetAdjustmentBehavior="automatic"
      ListEmptyComponent={<Text style={styles.empty}>Every SMS was recognized.</Text>}
      renderItem={({ item }) => (
        <View style={styles.row}>
          <Text style={styles.body} selectable>
            {item.body}
          </Text>
          <View style={styles.footer}>
            <Text style={styles.meta}>Received {item.receivedAt.slice(0, 16).replace('T', ' ')} UTC</Text>
            <Pressable onPress={() => confirmDelete(item)} accessibilityRole="button" hitSlop={8}>
              <Text style={styles.delete}>Delete</Text>
            </Pressable>
          </View>
        </View>
      )}
    />
  );
}

const styles = StyleSheet.create({
  row: {
    gap: 8,
    paddingHorizontal: 16,
    paddingVertical: 12,
    borderBottomWidth: StyleSheet.hairlineWidth,
    borderBottomColor: colors.separator,
  },
  body: { fontSize: 15, color: colors.label },
  footer: { flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center' },
  meta: { fontSize: 13, color: colors.secondaryLabel },
  delete: { fontSize: 15, color: colors.destructive },
  empty: { padding: 32, textAlign: 'center', color: colors.secondaryLabel },
  error: { color: colors.destructive },
});
