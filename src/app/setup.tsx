import { Linking, ScrollView, StyleSheet, Text, View } from 'react-native';

import { GlassButton } from '@/components/glass-button';
import { colors } from '@/constants/colors';

// Set to an iCloud link of a shared automation once iOS is confirmed to import automations that way.
const AUTOMATION_SHARE_URL: string | null = null;

const STEPS = [
  { title: 'New automation', detail: 'In Shortcuts, add a “When I receive a message” automation.' },
  { title: 'Pick your banks', detail: 'Sender: 455 (BML), IslamicBank (MIB). Turn off Confirm Before Run.' },
  { title: 'Add “Log Bank SMS”', detail: 'Set Message to Shortcut Input.' },
];

export default function SetupScreen() {
  return (
    <ScrollView contentInsetAdjustmentBehavior="automatic" contentContainerStyle={styles.content}>
      {AUTOMATION_SHARE_URL && (
        <View style={styles.addAutomation}>
          <GlassButton
            prominent
            fullWidth
            label="Add the automation"
            icon="add-circle"
            onPress={() => Linking.openURL(AUTOMATION_SHARE_URL)}
          />
        </View>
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

      <GlassButton
        prominent
        fullWidth
        label="Open Shortcuts"
        icon="export-square"
        onPress={() => Linking.openURL('shortcuts://')}
      />
      <Text style={styles.footnote}>New purchases appear the next time you open Spentry.</Text>
    </ScrollView>
  );
}

const styles = StyleSheet.create({
  content: { paddingHorizontal: 20, paddingTop: 16, paddingBottom: 40 },
  addAutomation: { marginBottom: 28 },
  steps: { gap: 22, marginBottom: 32 },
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
  stepText: { flex: 1 },
  stepTitle: { fontSize: 17, lineHeight: 28, fontWeight: '600', color: colors.label },
  stepDetail: { fontSize: 15, lineHeight: 21, color: colors.secondaryLabel },
  footnote: { fontSize: 13, lineHeight: 18, color: colors.secondaryLabel, textAlign: 'center', marginTop: 12 },
});
