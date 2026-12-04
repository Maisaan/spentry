import { SymbolView } from 'expo-symbols';
import { useEffect } from 'react';
import { Keyboard, StyleSheet, Text, View } from 'react-native';
import { FullWindowOverlay } from 'react-native-screens';

import { GlassButton } from '@/components/glass-button';
import { colors } from '@/constants/colors';

import { unlock, useLockState, watchAppActivity } from './app-lock';
import { lockScreenMode } from './lock-state';

export function AppLockGate() {
  const lockState = useLockState();
  const mode = lockScreenMode(lockState);

  useEffect(watchAppActivity, []);

  useEffect(() => {
    // The keyboard lives in its own window, above the overlay.
    if (mode === 'locked') Keyboard.dismiss();
  }, [mode]);

  if (mode === 'hidden') return null;

  // Window-level, because formSheet screens are native modals that sit above any view in this layout.
  return (
    <FullWindowOverlay>
      <View style={styles.screen}>
        <SymbolView name="lock.fill" size={44} tintColor={colors.secondaryLabel} />
        {mode === 'locked' && (
          <>
            <Text style={styles.title}>Spentry is locked</Text>
            <GlassButton
              label="Unlock"
              systemImage="faceid"
              prominent
              size="large"
              isDisabled={lockState.isAuthenticating}
              onPress={unlock}
            />
          </>
        )}
      </View>
    </FullWindowOverlay>
  );
}

const styles = StyleSheet.create({
  screen: {
    ...StyleSheet.absoluteFill,
    alignItems: 'center',
    justifyContent: 'center',
    gap: 20,
    backgroundColor: colors.background,
  },
  title: { fontSize: 20, fontWeight: '600', color: colors.label },
});
