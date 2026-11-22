import { requireNativeModule } from 'expo';

type BackupExclusionModule = {
  excludeDirectoryFromBackup(path: string): Promise<void>;
};

// Native side: native/BackupExclusion.swift.
export function excludeDirectoryFromBackup(path: string): Promise<void> {
  return requireNativeModule<BackupExclusionModule>('BackupExclusion').excludeDirectoryFromBackup(path);
}
