import { ActionSheetIOS } from 'react-native';

import { CATEGORIES, type CategoryId } from '@/transactions/categories';

export function pickCategory(title: string, onPick: (category: CategoryId) => void) {
  ActionSheetIOS.showActionSheetWithOptions(
    { title, options: [...CATEGORIES.map((category) => category.label), 'Cancel'], cancelButtonIndex: CATEGORIES.length },
    (index) => {
      if (index < CATEGORIES.length) onPick(CATEGORIES[index].id);
    },
  );
}
