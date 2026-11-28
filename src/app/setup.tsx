import { SymbolView, type SymbolViewProps } from 'expo-symbols';
import { Linking, Pressable, ScrollView, StyleSheet, Text, View } from 'react-native';

import { colors } from '@/constants/colors';

// Set to an iCloud link of a shared automation once iOS is confirmed to import automations that way.
const AUTOMATION_SHARE_URL: string | null = null;

const STEPS = [
  {
    title: 'Create a Message automation',
    detail: 'In Shortcuts, open Automation, tap +, and choose Message.',
  },
  {
    title: 'Pick your banks',
    detail: 'Under Sender, add BML and MIB as they appear in Messages. Choose Run Immediately, then Next.',
  },
  {
    title: 'Add “Log Bank SMS”',
    detail:
      'Start a new blank automation, search for Spentry and add Log Bank SMS. Tap Message, choose Shortcut Input, then tap it again and pick Content.',
  },
];

export default function SetupScreen() {
  return (
    <ScrollView contentInsetAdjustmentBehavior="automatic" contentContainerStyle={styles.content}>
      <Text style={styles.intro}>
        iOS doesn&apos;t let apps read your texts. A Shortcuts automation hands each bank SMS to Spentry instead,
        and only the texts from the senders you pick.
      </Text>

      {AUTOMATION_SHARE_URL && (
        <PrimaryButton
          label="Add the automation"
          symbol="plus.circle.fill"
          onPress={() => Linking.openURL(AUTOMATION_SHARE_URL)}
        />
      )}

      <View style={styles.steps}>
        {STEPS.map((step, index) => (
          <View key={step.title} style={styles.step}>
            <View style={styles.stepNumber}>
              <Text style={styles.stepNumberLabel}>{index + 1}</Text>
            </View>
            <View style={styles.stepText}>
              <Text style={styles.stepTitle}>{step.title}</Text>
              <Text style={styles.stepDetail}>{step.detail}</Text>
            </View>
          </View>
        ))}
      </View>

      <PrimaryButton label="Open Shortcuts" symbol="arrow.up.forward.app" onPress={() => Linking.openURL('shortcuts://')} />
      <Text style={styles.footnote}>
        Purchases appear here the next time you open Spentry. Card purchases are read automatically; a BML
        one-time password shows up as a possible transfer for you to confirm.
      </Text>
    </ScrollView>
  );
}

function PrimaryButton({ label, symbol, onPress }: { label: string; symbol: SymbolViewProps['name']; onPress: () => void }) {
  return (
    <Pressable onPress={onPress} accessibilityRole="button" style={({ pressed }) => [styles.button, pressed && styles.pressed]}>
      <SymbolView name={symbol} size={18} tintColor="white" />
      <Text style={styles.buttonLabel}>{label}</Text>
    </Pressable>
  );
}

const styles = StyleSheet.create({
  content: { paddingHorizontal: 20, paddingTop: 4, paddingBottom: 40, gap: 20 },
  intro: { fontSize: 16, lineHeight: 22, color: colors.secondaryLabel },
  steps: { gap: 16 },
  step: { flexDirection: 'row', gap: 14 },
  stepNumber: {
    width: 28,
    height: 28,
    borderRadius: 14,
    alignItems: 'center',
    justifyContent: 'center',
    backgroundColor: colors.accent,
  },
  stepNumberLabel: { fontSize: 15, fontWeight: '700', color: 'white' },
  stepText: { flex: 1, gap: 2 },
  stepTitle: { fontSize: 17, fontWeight: '600', color: colors.label },
  stepDetail: { fontSize: 15, lineHeight: 21, color: colors.secondaryLabel },
  button: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'center',
    gap: 8,
    paddingVertical: 14,
    borderRadius: 14,
    backgroundColor: colors.accent,
  },
  pressed: { opacity: 0.8 },
  buttonLabel: { fontSize: 17, fontWeight: '600', color: 'white' },
  footnote: { fontSize: 13, lineHeight: 18, color: colors.secondaryLabel },
});
