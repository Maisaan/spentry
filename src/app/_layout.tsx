import { DarkTheme, DefaultTheme, Stack, ThemeProvider, type ErrorBoundaryProps } from 'expo-router';
import { SQLiteProvider, type SQLiteDatabase } from 'expo-sqlite';
import { Pressable, StyleSheet, Text, useColorScheme, View } from 'react-native';
import { GestureHandlerRootView } from 'react-native-gesture-handler';
import { KeyboardProvider } from 'react-native-keyboard-controller';

import { colors } from '@/constants/colors';
import { migrateDatabase } from '@/db/database';
import { snapshotDatabase } from '@/db/database-copies';
import { reparseUnrecognizedSms } from '@/db/sms-store';
import { HouseholdProvider } from '@/household/household-provider';
import { AppLockGate } from '@/lock/app-lock-gate';
import { excludeDirectoryFromBackup } from '@/native/backup-exclusion';
import { BankSmsInboxProvider } from '@/sms/bank-sms-inbox-provider';

async function prepareDatabase(db: SQLiteDatabase) {
  // Bank SMS stay on this device only: no iCloud or computer backups. Covers the WAL sidecars too.
  await excludeDirectoryFromBackup(db.databasePath.slice(0, db.databasePath.lastIndexOf('/')));
  await migrateDatabase(db, {
    beforeMigrating: (appliedCount) => snapshotDatabase(db, `spentry-v${appliedCount}.db`),
  });
  await reparseUnrecognizedSms(db);
}

export default function RootLayout() {
  const colorScheme = useColorScheme();

  return (
    <GestureHandlerRootView style={styles.root}>
      <KeyboardProvider>
        <ThemeProvider value={colorScheme === 'dark' ? DarkTheme : DefaultTheme}>
          <SQLiteProvider databaseName="spentry.db" onInit={prepareDatabase}>
            <BankSmsInboxProvider>
              <HouseholdProvider>
                <Stack screenOptions={{ contentStyle: { backgroundColor: colors.background } }}>
                  <Stack.Screen name="index" />
                  <Stack.Screen name="review" options={{ title: 'Review', headerLargeTitleEnabled: true }} />
                  <Stack.Screen name="setup" options={{ title: 'SMS logging', headerLargeTitleEnabled: true }} />
                  <Stack.Screen name="capture-log" options={{ title: 'Capture log', headerLargeTitleEnabled: true }} />
                  <Stack.Screen name="settings" options={{ title: 'Settings', headerLargeTitleEnabled: true }} />
                  <Stack.Screen
                    name="add"
                    options={{
                      presentation: 'formSheet',
                      sheetAllowedDetents: [1],
                      sheetGrabberVisible: true,
                      headerShown: false,
                    }}
                  />
                  <Stack.Screen name="category/[id]" options={{ headerLargeTitleEnabled: true }} />
                  <Stack.Screen name="lending" options={{ title: 'Lending', headerLargeTitleEnabled: true }} />
                  <Stack.Screen name="household" options={{ title: 'Household', headerLargeTitleEnabled: true }} />
                  {['household-create', 'household-join', 'household-ratio'].map((name) => (
                    <Stack.Screen
                      key={name}
                      name={name}
                      options={{
                        presentation: 'formSheet',
                        sheetAllowedDetents: 'fitToContents',
                        sheetGrabberVisible: true,
                        headerShown: false,
                      }}
                    />
                  ))}
                  <Stack.Screen
                    name="add-repayment"
                    options={{
                      presentation: 'formSheet',
                      sheetAllowedDetents: 'fitToContents',
                      sheetGrabberVisible: true,
                      headerShown: false,
                    }}
                  />
                  <Stack.Screen
                    name="choose-category"
                    options={{
                      presentation: 'formSheet',
                      sheetAllowedDetents: 'fitToContents',
                      sheetGrabberVisible: true,
                      headerShown: false,
                    }}
                  />
                  <Stack.Screen
                    name="transaction/[id]"
                    options={{
                      presentation: 'formSheet',
                      sheetAllowedDetents: 'fitToContents',
                      sheetGrabberVisible: true,
                      headerShown: false,
                    }}
                  />
                </Stack>
              </HouseholdProvider>
            </BankSmsInboxProvider>
          </SQLiteProvider>
          <AppLockGate />
        </ThemeProvider>
      </KeyboardProvider>
    </GestureHandlerRootView>
  );
}

export function ErrorBoundary({ error, retry }: ErrorBoundaryProps) {
  return (
    <View style={styles.errorScreen}>
      <Text style={styles.errorTitle}>Spentry couldn&apos;t start</Text>
      <Text style={styles.errorMessage}>{error.message}</Text>
      <Pressable onPress={retry} accessibilityRole="button">
        <Text style={styles.retry}>Try again</Text>
      </Pressable>
    </View>
  );
}

const styles = StyleSheet.create({
  root: { flex: 1 },
  errorScreen: {
    flex: 1,
    justifyContent: 'center',
    padding: 32,
    gap: 12,
    backgroundColor: colors.background,
  },
  errorTitle: { fontSize: 20, fontWeight: '600', color: colors.label },
  errorMessage: { fontSize: 15, color: colors.secondaryLabel },
  retry: { fontSize: 17, color: colors.tint },
});
