import { router, Stack } from 'expo-router';
import { useSQLiteContext } from 'expo-sqlite';
import { Alert } from 'react-native';

import { setMyDisplayName, type Household } from '@/db/household-store';
import { describeError } from '@/describe-error';
import { useHouseholdActions } from '@/household/household-provider';
import { describeRatio } from '@/household/ratio-text';

import { ICONSAX_TOOLBAR_ICONS } from './iconsax-toolbar-icons';

export function HouseholdMenu({ household }: { household: Household }) {
  const db = useSQLiteContext();
  const actions = useHouseholdActions();
  const myName = household.members.find((m) => m.memberId === household.myMemberId)?.displayName ?? '';

  const fail = (title: string) => (error: unknown) => Alert.alert(title, describeError(error));

  const renameMe = () =>
    Alert.prompt(
      'Your Name',
      'How others in the household see you.',
      (name) => {
        if (name.trim() !== myName) setMyDisplayName(db, name).catch(fail('Couldn’t save your name'));
      },
      'plain-text',
      myName,
    );

  const confirmLeave = () =>
    Alert.alert(
      household.isHead ? 'Delete the household?' : 'Leave the household?',
      household.isHead
        ? 'It ends for everyone, and what they shared disappears from their phones. Your own transactions stay here.'
        : 'What others shared disappears from this phone. Your own transactions stay here.',
      [
        { text: 'Cancel', style: 'cancel' },
        {
          text: household.isHead ? 'Delete' : 'Leave',
          style: 'destructive',
          onPress: () => actions.leave().catch(fail('Couldn’t leave')),
        },
      ],
    );

  return (
    <Stack.Toolbar placement="right">
      <Stack.Toolbar.Menu
        icon={ICONSAX_TOOLBAR_ICONS.more}
        iconRenderingMode="template"
        accessibilityLabel="Manage household">
        <Stack.Toolbar.MenuAction
          icon={ICONSAX_TOOLBAR_ICONS.profileCircle}
          iconRenderingMode="template"
          subtitle={myName}
          onPress={renameMe}>
          Your Name
        </Stack.Toolbar.MenuAction>
        <Stack.Toolbar.MenuAction
          icon={ICONSAX_TOOLBAR_ICONS.percentageCircle}
          iconRenderingMode="template"
          subtitle={describeRatio(household)}
          onPress={() => router.push('/household-ratio')}>
          Split
        </Stack.Toolbar.MenuAction>
        <Stack.Toolbar.MenuAction
          icon={ICONSAX_TOOLBAR_ICONS.userAdd}
          iconRenderingMode="template"
          hidden={!household.isHead}
          onPress={() => actions.manageMembers().catch(fail('Couldn’t open sharing'))}>
          Invite or Manage People
        </Stack.Toolbar.MenuAction>
        <Stack.Toolbar.MenuAction
          icon={household.isHead ? ICONSAX_TOOLBAR_ICONS.trash : ICONSAX_TOOLBAR_ICONS.logout}
          iconRenderingMode="template"
          destructive
          onPress={confirmLeave}>
          {household.isHead ? 'Delete Household' : 'Leave Household'}
        </Stack.Toolbar.MenuAction>
      </Stack.Toolbar.Menu>
    </Stack.Toolbar>
  );
}
