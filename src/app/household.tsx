import { router } from 'expo-router';
import type { ReactNode } from 'react';
import { Pressable, ScrollView, SectionList, StyleSheet, Text, View } from 'react-native';

import { CategoryIcon } from '@/components/category-icon';
import { RowSeparator } from '@/components/day-section';
import { GlassButton } from '@/components/glass-button';
import { HouseholdMenu } from '@/components/household-menu';
import { colors } from '@/constants/colors';
import type { Database } from '@/db/database';
import { getHousehold, listHouseholdEntries, type Household, type HouseholdEntry } from '@/db/household-store';
import { useDatabaseQuery } from '@/db/use-database-query';
import { outstandingBalances } from '@/household/balances';
import { useHouseholdActions } from '@/household/household-provider';
import { dayTitle, maldivesToday } from '@/transactions/calendar';
import { isCategoryId } from '@/transactions/categories';
import { formatAmount, formatMoney } from '@/transactions/money';

const RECENT_COUNT = 50;
const HOUSEHOLD_PITCH =
  'Share spending with a partner or housemates through iCloud. They see the transactions you log from then on, as yours; anything older stays private. You choose what to split.';

async function loadHousehold(db: Database) {
  const [household, entries] = await Promise.all([getHousehold(db), listHouseholdEntries(db)]);
  return household && { household, entries };
}

export default function HouseholdScreen() {
  const query = useDatabaseQuery(loadHousehold);

  if (query.status === 'loading') return null;
  if (query.status === 'error') {
    return (
      <MessageScreen>
        <Text style={[styles.message, styles.error]}>{query.message}</Text>
      </MessageScreen>
    );
  }
  if (!query.data) return <NoHousehold />;
  const { household, entries } = query.data;

  const unsettled = entries.filter((entry) => unpaidShares(entry).length > 0);
  const lent = entries.filter((entry) => entry.lentRepaidMinor !== null && entry.lentRepaidMinor < entry.amountMinor);
  const sections = [
    { title: 'Not settled', data: unsettled },
    { title: 'Lent', data: lent },
    { title: 'Recent', data: entries.slice(0, RECENT_COUNT) },
  ].filter((section) => section.data.length > 0);
  const today = maldivesToday(new Date());

  return (
    <>
      <HouseholdMenu household={household} />
      <SectionList
        sections={sections}
        keyExtractor={(entry, index) => `${entry.recordName}-${index}`}
        renderItem={({ item, section }) => (
          <EntryRow entry={item} household={household} detail={entryDetail(item, section.title, household, today)} />
        )}
        renderSectionHeader={({ section }) => <Text style={styles.sectionTitle}>{section.title}</Text>}
        ItemSeparatorComponent={RowSeparator}
        stickySectionHeadersEnabled={false}
        contentInsetAdjustmentBehavior="automatic"
        contentContainerStyle={styles.content}
        ListHeaderComponent={<Balances household={household} entries={entries} />}
        ListEmptyComponent={
          <Text style={styles.message}>
            {household.activatedAt
              ? 'Nothing here yet. Transactions you and others log from now on show up here.'
              : 'Waiting for someone to join. Invite people from the menu above.'}
          </Text>
        }
      />
    </>
  );
}

function MessageScreen({ children }: { children: ReactNode }) {
  return (
    <ScrollView contentInsetAdjustmentBehavior="automatic" contentContainerStyle={styles.messageContent}>
      {children}
    </ScrollView>
  );
}

function NoHousehold() {
  const actions = useHouseholdActions();

  return (
    <MessageScreen>
      <Text style={styles.emptyTitle}>You’re not in a household</Text>
      <Text style={styles.message}>{HOUSEHOLD_PITCH}</Text>
      {actions.isAvailable ? (
        <GlassButton label="Create Household" onPress={() => router.push('/household-create')} prominent fullWidth />
      ) : (
        <Text style={styles.message}>Households need the iOS app build with iCloud sync.</Text>
      )}
    </MessageScreen>
  );
}

function Balances({ household, entries }: { household: Household; entries: HouseholdEntry[] }) {
  const balances = outstandingBalances(entries, household.myMemberId);
  const nameOf = (memberId: string) => household.members.find((m) => m.memberId === memberId)?.displayName || 'Member';
  const lines = balances.flatMap((balance) => {
    const result: string[] = [];
    if (balance.owedToMeMinor > 0) {
      result.push(`${nameOf(balance.memberId)} owes you ${formatMoney({ currency: balance.currency, amountMinor: balance.owedToMeMinor })}`);
    }
    if (balance.iOweMinor > 0) {
      result.push(`You owe ${nameOf(balance.memberId)} ${formatMoney({ currency: balance.currency, amountMinor: balance.iOweMinor })}`);
    }
    return result;
  });

  const syncProblem = useHouseholdActions().problem;

  return (
    <View style={styles.summary}>
      {syncProblem && <Text style={[styles.detail, styles.error]}>Household sync: {syncProblem}</Text>}
      <Text style={styles.title}>{household.name}</Text>
      {lines.length === 0 ? (
        <Text style={styles.detail}>All shared expenses are settled.</Text>
      ) : (
        lines.map((line) => (
          <Text key={line} style={styles.balance}>
            {line}
          </Text>
        ))
      )}
      <Text style={styles.detail}>Each person marks their own shared expenses paid once they’re paid back.</Text>
    </View>
  );
}

function EntryRow({ entry, household, detail }: { entry: HouseholdEntry; household: Household; detail: string }) {
  const { transactionId } = entry;
  const open = transactionId === null ? undefined : () => router.push({ pathname: '/transaction/[id]', params: { id: transactionId } });
  const myShare = entry.split?.shares[household.myMemberId];

  return (
    <Pressable
      onPress={open}
      disabled={!open}
      accessibilityRole={open ? 'button' : undefined}
      style={({ pressed }) => [styles.row, pressed && styles.pressed]}>
      <CategoryIcon category={isCategoryId(entry.category) ? entry.category : 'other'} />
      <View style={styles.details}>
        <Text style={styles.merchant} numberOfLines={1}>
          {entry.title}
        </Text>
        <Text style={styles.meta} numberOfLines={1}>
          {detail}
        </Text>
      </View>
      <View style={styles.amountColumn}>
        <Text style={styles.amount}>{formatMoney(entry)}</Text>
        {myShare !== undefined && <Text style={styles.meta}>yours {formatAmount(myShare)}</Text>}
      </View>
    </Pressable>
  );
}

function unpaidShares(entry: HouseholdEntry): [memberId: string, share: number][] {
  if (!entry.split) return [];
  const { shares, paid } = entry.split;
  return Object.entries(shares).filter(([id, share]) => id !== entry.memberId && share > 0 && !paid.includes(id));
}

function entryDetail(entry: HouseholdEntry, section: string, household: Household, today: string): string {
  const who = entry.isMine ? 'You' : entry.memberName;
  const day = dayTitle(entry.occurredAt.slice(0, 10), today);
  if (section === 'Not settled') {
    const owing = unpaidShares(entry).map(([id, share]) => {
      const name = id === household.myMemberId ? 'you' : household.members.find((m) => m.memberId === id)?.displayName || 'Member';
      return `${name} ${formatAmount(share)}`;
    });
    return `${who} paid · owed by ${owing.join(', ')}`;
  }
  if (section === 'Lent') return `${who} lent · ${formatAmount(entry.lentRepaidMinor ?? 0)} back · ${day}`;
  return `${who} · ${day}${entry.split ? ' · shared' : ''}`;
}

const styles = StyleSheet.create({
  content: { paddingBottom: 24 },
  summary: { paddingHorizontal: 20, paddingTop: 4, gap: 4 },
  title: { fontSize: 15, fontWeight: '600', color: colors.secondaryLabel },
  balance: { fontSize: 22, fontWeight: '600', color: colors.label, fontVariant: ['tabular-nums'] },
  detail: { fontSize: 13, lineHeight: 18, color: colors.secondaryLabel, marginTop: 4 },
  sectionTitle: {
    fontSize: 13,
    fontWeight: '600',
    textTransform: 'uppercase',
    color: colors.secondaryLabel,
    paddingHorizontal: 20,
    paddingTop: 20,
    paddingBottom: 6,
  },
  row: { flexDirection: 'row', alignItems: 'center', gap: 12, paddingHorizontal: 20, height: 60, backgroundColor: colors.background },
  pressed: { backgroundColor: colors.groupedFill },
  details: { flex: 1, gap: 1 },
  merchant: { fontSize: 16, fontWeight: '500', color: colors.label },
  meta: { fontSize: 13, color: colors.secondaryLabel },
  amountColumn: { alignItems: 'flex-end', gap: 1 },
  amount: { fontSize: 16, fontWeight: '500', fontVariant: ['tabular-nums'], color: colors.label },
  message: { padding: 32, textAlign: 'center', fontSize: 15, color: colors.secondaryLabel },
  messageContent: { paddingHorizontal: 20, paddingTop: 24, gap: 12 },
  emptyTitle: { fontSize: 20, fontWeight: '600', textAlign: 'center', color: colors.label },
  error: { color: colors.destructive },
});
