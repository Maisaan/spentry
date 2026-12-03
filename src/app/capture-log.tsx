import * as Clipboard from 'expo-clipboard';
import { FlatList, StyleSheet, Text, View } from 'react-native';

import { GlassButton } from '@/components/glass-button';
import { colors } from '@/constants/colors';
import { listSmsPurchasesSince } from '@/db/capture-store';
import type { Database } from '@/db/database';
import { useDatabaseQuery } from '@/db/use-database-query';
import {
  buildCaptureReport,
  captureLogStart,
  type CaptureReport,
  type MissedPurchase,
  type ReportedRun,
} from '@/sms/capture-report';
import { listCaptureRuns } from '@/sms/capture-run-log';
import { fullDateTime } from '@/transactions/calendar';

const runTimeFormat = new Intl.DateTimeFormat('en-GB', { dateStyle: 'medium', timeStyle: 'medium' });
const logStartFormat = new Intl.DateTimeFormat('en-GB', { dateStyle: 'medium', timeStyle: 'short' });

async function loadCaptureReport(db: Database): Promise<CaptureReport> {
  const runs = await listCaptureRuns();
  const logStart = captureLogStart(runs);
  return buildCaptureReport(runs, logStart ? await listSmsPurchasesSince(db, logStart) : []);
}

export default function CaptureLogScreen() {
  const report = useDatabaseQuery(loadCaptureReport);

  if (report.status === 'loading') return null;
  if (report.status === 'error') {
    return <Text style={[styles.empty, styles.problem]}>Couldn&apos;t load the capture log: {report.message}</Text>;
  }

  return (
    <FlatList
      data={report.data.runs}
      keyExtractor={(run) => run.id}
      contentInsetAdjustmentBehavior="automatic"
      contentContainerStyle={styles.content}
      ListHeaderComponent={<Summary report={report.data} />}
      renderItem={({ item }) => <RunRow run={item} />}
    />
  );
}

function Summary({ report }: { report: CaptureReport }) {
  const { totals, missed, loggingSince } = report;
  if (loggingSince === null) {
    return (
      <Text style={styles.intro}>
        The Shortcuts automation hasn&apos;t handed Spentry a text since this log was added. Each one will be noted
        here, with whether the phone was locked and whether Spentry had to be woken for it.
      </Text>
    );
  }

  return (
    <View style={styles.summary}>
      <Text style={styles.intro}>
        Every text the Shortcuts automation has handed to Spentry since {logStartFormat.format(loggingSince)}. A
        purchase you pasted in, or logged from its payment password, counts as missed.
      </Text>
      <View style={styles.group}>
        <TotalRow label="Automation runs" value={totals.runs} />
        <TotalRow label="While the phone was locked" value={totals.whileLocked} />
        <TotalRow label="Had to wake Spentry" value={totals.wokeApp} />
        <TotalRow label="Runs with a problem" value={totals.withProblem} />
        <TotalRow label="Missed purchases" value={totals.missed} />
      </View>
      <GlassButton
        fullWidth
        label="Copy log"
        systemImage="doc.on.doc"
        onPress={() => Clipboard.setStringAsync(JSON.stringify(report, null, 2))}
      />
      {missed.length > 0 && <Text style={styles.sectionTitle}>Missed purchases</Text>}
      {missed.map((purchase) => (
        <MissedRow key={`${purchase.occurredAt} ${purchase.merchant}`} purchase={purchase} />
      ))}
      <Text style={styles.sectionTitle}>Automation runs</Text>
    </View>
  );
}

function TotalRow({ label, value }: { label: string; value: number }) {
  return (
    <View style={styles.totalRow}>
      <Text style={styles.totalLabel}>{label}</Text>
      <Text style={styles.totalValue}>{value}</Text>
    </View>
  );
}

function MissedRow({ purchase }: { purchase: MissedPurchase }) {
  const offset = purchase.nearestRunOffsetSeconds;
  return (
    <View style={styles.row}>
      <Text style={styles.rowTitle}>{purchase.merchant}</Text>
      <Text style={styles.rowDetail}>{fullDateTime(purchase.occurredAt)}</Text>
      <Text style={styles.rowDetail}>
        {purchase.loggedBy === 'pasted' ? 'Pasted in' : 'Logged from its password'} · nearest automation run{' '}
        {formatDuration(Math.abs(offset))} {offset < 0 ? 'before' : 'after'}
      </Text>
    </View>
  );
}

function RunRow({ run }: { run: ReportedRun }) {
  const circumstances = [run.deviceWasLocked && 'Phone locked', run.wokeApp && 'Woke Spentry'].filter(Boolean);
  return (
    <View style={styles.row}>
      <Text style={styles.rowTitle}>{runTimeFormat.format(run.startedAt)}</Text>
      <Text style={styles.rowDetail}>{run.purchase ? describeSavedPurchase(run.purchase) : 'No purchase logged from it'}</Text>
      {circumstances.length > 0 && <Text style={styles.rowDetail}>{circumstances.join(' · ')}</Text>}
      {run.problem && <Text style={[styles.rowDetail, styles.problem]}>{run.problem}</Text>}
    </View>
  );
}

function describeSavedPurchase({ merchant, secondsAfterPurchase }: NonNullable<ReportedRun['purchase']>): string {
  if (secondsAfterPurchase <= 0) return `${merchant} · arrived right away`;
  return `${merchant} · arrived ${formatDuration(secondsAfterPurchase)} after the purchase`;
}

function formatDuration(seconds: number): string {
  if (seconds < 90) return `${seconds} s`;
  if (seconds < 90 * 60) return `${Math.round(seconds / 60)} min`;
  if (seconds < 48 * 3600) return `${Math.round(seconds / 3600)} h`;
  return `${Math.round(seconds / 86_400)} days`;
}

const styles = StyleSheet.create({
  content: { paddingHorizontal: 20, paddingTop: 4, paddingBottom: 40, gap: 10 },
  summary: { gap: 16 },
  intro: { fontSize: 16, lineHeight: 22, color: colors.secondaryLabel },
  empty: { padding: 32, textAlign: 'center', fontSize: 15, color: colors.secondaryLabel },
  group: { borderRadius: 12, backgroundColor: colors.groupedFill, paddingLeft: 14 },
  totalRow: { flexDirection: 'row', alignItems: 'center', minHeight: 44, paddingRight: 14, gap: 12 },
  totalLabel: { flex: 1, fontSize: 16, color: colors.label },
  totalValue: { fontSize: 16, fontVariant: ['tabular-nums'], color: colors.secondaryLabel },
  sectionTitle: { fontSize: 20, fontWeight: '600', color: colors.label, marginTop: 8 },
  row: { borderRadius: 12, padding: 12, gap: 2, backgroundColor: colors.groupedFill },
  rowTitle: { fontSize: 16, fontWeight: '600', color: colors.label },
  rowDetail: { fontSize: 14, lineHeight: 19, color: colors.secondaryLabel },
  problem: { color: colors.destructive },
});
