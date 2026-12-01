import { ScrollView, StyleSheet } from 'react-native';

import type { Source } from '@/db/sms-store';

import { GlassButton } from './glass-button';

export function SourceFilter({
  sources,
  selected,
  onChange,
}: {
  sources: Source[];
  selected: Source | undefined;
  onChange: (source: Source | undefined) => void;
}) {
  return (
    <ScrollView horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={styles.chips}>
      <GlassButton label="All" prominent={!selected} onPress={() => onChange(undefined)} />
      {sources.map((source) => (
        <GlassButton key={source} label={source} prominent={selected === source} onPress={() => onChange(source)} />
      ))}
    </ScrollView>
  );
}

const styles = StyleSheet.create({
  chips: { gap: 8, paddingHorizontal: 20, paddingTop: 16 },
});
