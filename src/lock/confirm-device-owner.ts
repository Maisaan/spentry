import * as LocalAuthentication from 'expo-local-authentication';

export type DeviceOwnerConfirmation = 'confirmed' | 'denied' | 'unprotected';

const ERRORS_OF_AN_UNPROTECTED_DEVICE: LocalAuthentication.LocalAuthenticationError[] = [
  'passcode_not_set',
  'not_enrolled',
];

export async function confirmDeviceOwner(promptMessage: string): Promise<DeviceOwnerConfirmation> {
  const enrolledLevel = await LocalAuthentication.getEnrolledLevelAsync();
  if (enrolledLevel === LocalAuthentication.SecurityLevel.NONE) return 'unprotected';

  const result = await LocalAuthentication.authenticateAsync({
    promptMessage,
    cancelLabel: 'Cancel',
    fallbackLabel: 'Use Passcode',
    disableDeviceFallback: false,
  });
  if (result.success) return 'confirmed';
  return ERRORS_OF_AN_UNPROTECTED_DEVICE.includes(result.error) ? 'unprotected' : 'denied';
}
